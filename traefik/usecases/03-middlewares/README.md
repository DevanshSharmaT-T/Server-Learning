# 03 — Middlewares

**Level:** 🟡 Intermediate · **Time:** ~25 min

## Goal

Process requests on their way through Traefik: strip a path prefix, protect a route with a password, rate-limit another, add security headers, and bundle several middlewares into a reusable chain.

## Diagram

```
                     router            middlewares                         service
curl /api/users  ──> api      ──> strip-api ──> secure-headers ─────────────────┐
curl /admin/x    ──> admin    ──> admin-chain = admin-auth ──> strip-admin ──> secure-headers ──┼──> app:80
curl /limited/   ──> limited  ──> limit (429 above 2 req/s) ─────────────────────┘
```

A middleware can change the request (strip a prefix, add a header), change the response (add headers), or answer by itself without ever reaching the app (`401`, `429`).

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | Traefik + one `whoami` app. All middlewares and routers are labels on the app. |
| `verify.sh` | Checks each middleware and the chain |

## Run

```sh
docker compose up -d
curl http://localhost:8080/api/users
curl -i http://localhost:8080/admin/settings
curl -u admin:secret http://localhost:8080/admin/settings
```

Open the dashboard at <http://localhost:8081/dashboard/> → **HTTP → Middlewares** to see all of them, and click a router to see its middleware pipeline.

## Walkthrough

### Define, then attach

Every middleware needs two things:

```yaml
# 1. define it (name: strip-api, type: stripprefix)
- "traefik.http.middlewares.strip-api.stripprefix.prefixes=/api"

# 2. attach it to a router
- "traefik.http.routers.api.middlewares=strip-api,secure-headers"
```

A middleware that is defined but not listed on any router does nothing, and Traefik does not warn you. It still appears in the dashboard, which makes the mistake easy to miss. That is [Lab 03](../../labs/03-prefix-not-stripped/).

Middlewares run **in the order listed** on the router for the request, and in reverse order for the response.

### `stripPrefix`

```yaml
- "traefik.http.middlewares.strip-api.stripprefix.prefixes=/api"
```

```sh
curl -s localhost:8080/api/users | grep -E '^GET|^X-Forwarded-Prefix'
```

```
GET /users HTTP/1.1
X-Forwarded-Prefix: /api
```

The app sees `/users`. Traefik also sends `X-Forwarded-Prefix: /api`, so a well-behaved app can still build correct absolute links (`/api/users/42` instead of `/users/42`). Many frameworks read it when "trust proxy" is enabled.

Compare with Nginx, where the trailing `/` on `proxy_pass` does this implicitly. In Traefik, rewriting the path is always an explicit middleware. Related: `stripPrefixRegex`, `replacePath`, `replacePathRegex`, `addPrefix`.

### `basicAuth` and the `$$` escaping

```yaml
- "traefik.http.middlewares.admin-auth.basicauth.users=admin:$$2y$$10$$ObwHiXTP3yQsNFD0P0bW8.VtJl..."
- "traefik.http.middlewares.admin-auth.basicauth.removeheader=true"
- "traefik.http.middlewares.admin-auth.basicauth.headerfield=X-WebAuth-User"
```

`users` holds `user:hash` pairs (comma-separated for several users). Hashes can be bcrypt, SHA1 or Apache MD5; use **bcrypt**. Generate one with:

```sh
htpasswd -nbB admin secret                                    # if apache2-utils is installed
docker run --rm httpd:2.4-alpine htpasswd -nbB admin secret   # without installing anything
```

```
admin:$2y$05$Zk3...
```

The hash contains `$` characters. **Docker Compose interpolates `$` in `docker-compose.yml`** before anything else happens, so the label must use `$$` for each `$`; Compose turns `$$` back into a literal `$`. A quick way to convert:

```sh
htpasswd -nbB admin secret | sed -e 's/\$/\$\$/g'
```

This doubling is only for Compose files. In a file provider YAML file, in `traefik.yml`, or with `docker run -l '...'`, use the hash as-is.

Without `$$`, what happens depends on the hash:

- **bcrypt** (`$2y$...`): `$2` is not a valid variable name, so `docker compose up` refuses to start and reports an invalid interpolation format, suggesting you escape `$` with another `$`.
- **Apache MD5** (`$apr1$...`): `$apr1` *is* a valid variable name. Compose only warns that the variable is not set, replaces it with an empty string, and starts. The hash is now corrupted and every login fails with `401`. This silent version is the nastier one.

`removeheader=true` stops the `Authorization` header (which contains the password in base64) from reaching the app. `headerfield` passes the authenticated user name instead:

```sh
curl -s -u admin:secret localhost:8080/admin/ | grep -iE '^Authorization|^X-Webauth-User'
```

```
X-Webauth-User: admin
```

Basic auth sends the password with every request, only base64-encoded. Use it **only over HTTPS** outside a lab. For real users, use the `forwardAuth` middleware with an identity provider (Authelia, oauth2-proxy, Authentik...).

### `rateLimit`

```yaml
- "traefik.http.middlewares.limit.ratelimit.average=2"
- "traefik.http.middlewares.limit.ratelimit.period=1s"
- "traefik.http.middlewares.limit.ratelimit.burst=2"
```

A token bucket per client IP: on average 2 requests per `period`, with bursts of up to `burst` requests. Above that Traefik answers `429 Too Many Requests` without calling the app.

```sh
for i in $(seq 10); do curl -s -o /dev/null -w '%{http_code} ' localhost:8080/limited/; done; echo
```

```
200 200 429 429 429 429 429 429 429 429
```

The limit is per Traefik instance (in memory). With several Traefik replicas, each enforces its own limit. Behind a load balancer or CDN, all clients appear to come from its IP: set `ratelimit.sourcecriterion.ipstrategy.depth=1` to use the client IP from `X-Forwarded-For`, and only when that header comes from a proxy you trust.

### `headers`

```yaml
- "traefik.http.middlewares.secure-headers.headers.framedeny=true"
- "traefik.http.middlewares.secure-headers.headers.contenttypenosniff=true"
- "traefik.http.middlewares.secure-headers.headers.referrerpolicy=no-referrer"
- "traefik.http.middlewares.secure-headers.headers.customresponseheaders.X-Served-By=traefik"
- "traefik.http.middlewares.secure-headers.headers.customrequestheaders.X-Via-Traefik=yes"
```

| Option | Header produced |
| --- | --- |
| `framedeny=true` | `X-Frame-Options: DENY` (response) |
| `contenttypenosniff=true` | `X-Content-Type-Options: nosniff` (response) |
| `referrerpolicy=no-referrer` | `Referrer-Policy: no-referrer` (response) |
| `customresponseheaders.<Name>=<value>` | Any header on the response |
| `customrequestheaders.<Name>=<value>` | Any header on the request to the app |

Set a custom header to an empty value to **remove** it, e.g. `customresponseheaders.Server=` hides the backend's `Server` header.

The same middleware also handles HSTS (`stsseconds`, used in [usecase 04](../04-tls/)), CORS (`accesscontrolallow...` options) and a content security policy (`contentsecuritypolicy`).

```sh
curl -sI localhost:8080/api/ | grep -iE 'x-frame|x-content|referrer|x-served'
```

### `chain`

```yaml
- "traefik.http.middlewares.admin-chain.chain.middlewares=admin-auth,strip-admin,secure-headers"
- "traefik.http.routers.admin.middlewares=admin-chain"
```

A chain is a middleware made of other middlewares. Define the security policy once ("authenticate, rewrite, add headers") and attach it to many routers by one name.

Order matters. `admin-auth` comes first so that unauthenticated requests are rejected before any other work. If the order were `strip-admin,admin-auth`, the result would be the same here, but a logging or rate-limit middleware placed before auth would also count rejected requests.

### Referencing middlewares across providers: `@docker`, `@file`

All middlewares here are defined and used inside the Docker provider, so short names work. If a middleware were defined in a file provider file (common for shared policies), a Docker label must reference it with the provider suffix:

```yaml
- "traefik.http.routers.api.middlewares=strip-api,secure-headers@file"
```

The reverse, a file provider router using a middleware from these labels, would write `strip-api@docker`. A wrong or missing suffix makes Traefik report that the middleware does not exist, and the router is disabled (`404`). [Usecase 04](../04-tls/) uses `@file`.

Middlewares defined on one container can be used by routers on **other** containers too: they all belong to the same `docker` provider.

## Verify

```sh
./verify.sh
```

## Gotchas

- Defined but not attached: the middleware silently does nothing.
- A typo in a middleware name on a router (e.g. `strip-apl`) disables the **whole router**: requests get `404 page not found`, and the dashboard shows the error.
- `stripprefix.prefixes=/api` with `PathPrefix(`/api`)` also strips `/apiary` to `/ary`. Match `` PathPrefix(`/api/`) || Path(`/api`) `` if that matters.
- Health checks and rate limits are independent: a health check never counts against the rate limit, because Traefik sends it directly to the server, not through the router.
- The `headers` middleware's security options only apply to responses. To add the same headers to **every** router, attach the middleware to the entrypoint instead: `--entrypoints.web.http.middlewares=secure-headers@docker`.

## Try next

- Generate a hash for your own user (`docker run --rm httpd:2.4-alpine htpasswd -nbB me mypass`), add it as a second user (comma-separated), and log in with both.
- Paste the hash with single `$` into the label and run `docker compose up -d`. Read the error. Then try an MD5 hash (`htpasswd -nbm admin secret`) with single `$`: Compose starts, but can you log in?
- Swap the order in `admin-chain` to `strip-admin,admin-auth,secure-headers`. What does a request without credentials return now? Why is that the same?
- Add `traefik.http.middlewares.limit.ratelimit.average=100` and rerun the burst loop.

## Clean up

```sh
docker compose down
```
