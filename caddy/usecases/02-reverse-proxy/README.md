# 02 — Reverse Proxy

**Level:** 🟢 Beginner · **Time:** ~15 min

## Goal

Put Caddy in front of an application so `/api/*` requests are forwarded to it with the `/api` prefix removed, while the app itself is never exposed to the outside.

## Diagram

```
                      ┌─ Docker network ──────────────────┐
curl :8080/api/users ─┼─> caddy:80 ──GET /users──> app:80 │
                      └───────────────────────────────────┘
```

The backend is [`traefik/whoami`](https://github.com/traefik/whoami): it replies with the exact request it received. Perfect for seeing what a proxy changes.

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | Starts Caddy and the `app` backend |
| `Caddyfile` | Routing and proxy rules |
| `verify.sh` | Checks it works |

## Run

```sh
docker compose up -d
curl http://localhost:8080/api/users
```

Output (abridged):

```
Hostname: app
GET /users HTTP/1.1
Host: localhost:8080
X-Forwarded-For: 172.18.0.1
X-Forwarded-Host: localhost:8080
X-Forwarded-Proto: http
X-Real-Ip: 172.18.0.1
```

## Walkthrough

### Three `handle` blocks

```caddy
handle /healthz { ... }
handle_path /api/* { ... }
handle { ... }
```

`handle` blocks at the same level are **mutually exclusive**: only the first one that matches runs, like `if / else if / else`. A `handle` with no matcher is the fallback and always goes last, wherever you write it.

This is the default way to structure a Caddy site that does more than one thing. Without it, Caddy's built-in directive order decides what runs, which is the subject of [Lab 03](../../labs/03-directive-order/).

### `handle_path` strips the prefix

```caddy
handle_path /api/* {
	reverse_proxy app:80
}
```

`handle_path` works like `handle`, then removes the matched prefix from the path before running what is inside. `/api/users` becomes `/users`. The query string is untouched.

| Block | Request | Backend receives |
| --- | --- | --- |
| `handle /api/*` | `/api/users` | `/api/users` |
| `handle_path /api/*` | `/api/users` | `/users` |
| `handle_path /api/*` | `/api/users?page=2` | `/users?page=2` |
| `handle_path /api/*` | `/api` | (no match: falls through to the fallback) |

`handle_path /api/*` is the Caddy equivalent of Nginx's `location /api/ { proxy_pass http://app/; }`.

### `reverse_proxy`

```caddy
reverse_proxy app:80
```

- `app` is the Docker Compose service name. Compose provides DNS for it on the shared network.
- `:80` is the port the app listens on **inside its container**. No `ports:` mapping is needed for Caddy to reach it.
- Caddy resolves `app` when it connects, not at startup. If the app is missing, Caddy still starts; requests get `502`.

### Headers: what Caddy does for you

The app now talks to Caddy, not to the client. Nginx needs four `proxy_set_header` lines to fix that. Caddy does most of it by default:

| Header | Caddy default | Why the app needs it |
| --- | --- | --- |
| `Host` | Passed through unchanged (`localhost:8080`) | Build correct absolute URLs, pick the right tenant/site |
| `X-Forwarded-For` | Set to the client IP | Client IP for logs, rate limits |
| `X-Forwarded-Proto` | `http` or `https` | Know the client used HTTPS (see usecase 04) |
| `X-Forwarded-Host` | Original `Host` | Same as `Host`, for apps that read this one |
| `X-Real-IP` | **Not set** | Some apps read this instead of `X-Forwarded-For` |

So the only header line here adds `X-Real-IP`:

```caddy
header_up X-Real-IP {remote_host}
```

`header_up` changes request headers going **up** to the backend; `header_down` changes response headers coming **down** from it. `{remote_host}` is a placeholder for the client's IP. Other forms: `header_up -X-Debug` removes a header, `header_up Host {upstream_hostport}` sends the backend's own address as `Host` (needed for some external services that check it).

By default Caddy **ignores** `X-Forwarded-For` sent by the client and replaces it with the real client IP, so a client cannot spoof it. If Caddy itself sits behind another proxy or CDN, list that proxy in the `trusted_proxies` server option so Caddy keeps its headers.

Note that Caddy keeps the port in `Host` (`localhost:8080`), while Nginx's `$host` drops it.

### Timeouts

```caddy
transport http {
	dial_timeout 5s
	response_header_timeout 30s
}
```

`dial_timeout` is how long to wait for the TCP connection to the app. `response_header_timeout` is how long the app may take to start sending its response. When a timeout fires, the client gets a `504 Gateway Timeout`; when the connection is refused outright, a `502 Bad Gateway`. Caddy's defaults are generous; short dial timeouts fail fast when the app is down.

## Verify

```sh
./verify.sh
```

Watch the request flow live in two terminals. Access logs are off by default in Caddy, so add `log` inside the `:80 { }` block and reload first:

```sh
docker compose exec -w /etc/caddy caddy caddy reload
docker compose logs -f caddy
curl http://localhost:8080/api/hello
```

## Gotchas

- `/api/*` does not match `/api` (no trailing slash). If you need both, `handle_path` cannot help, because it accepts only one path. Use a named matcher `@api path /api /api/*` with `handle @api`, and put `uri strip_prefix /api` before `reverse_proxy` inside it. A simpler alternative is `redir /api /api/` so clients end up on the matching path.
- Stop the app (`docker compose stop app`) and request `/api/`: you get `502 Bad Gateway`, and the Caddy log shows why. See [troubleshooting](../../docs/05-troubleshooting.md#502-bad-gateway).
- Do not add `ports:` to the backend. The proxy should be the only way in.

## Try next

- Change `handle_path` to `handle`, reload, and check what path the app receives.
- Add `header_down X-Proxied-By Caddy` inside `reverse_proxy` and look for it with `curl -I http://localhost:8080/api/`.
- Add a second block `handle_path /admin/*` that proxies to the same app with `header_up X-Admin true`.
- Run `docker compose exec caddy caddy adapt --config /etc/caddy/Caddyfile --pretty` and find your three `handle` blocks in the JSON.

## Clean up

```sh
docker compose down -v
```
