# 04 — TLS / HTTPS

**Level:** 🟡 Intermediate · **Time:** ~25 min

## Goal

Serve the app over HTTPS with a certificate loaded through the file provider, redirect all HTTP traffic to HTTPS at the entrypoint, add HSTS with a middleware shared from a file, and understand how Let's Encrypt replaces the self-signed certificate for real domains.

## Diagram

```
                   ┌──────────────────────── Traefik ─────────────────────────┐
curl ──HTTP:8080───┼─> entrypoint web ──> 301 https://localhost:8443/...       │
curl ──HTTPS:8443──┼─> entrypoint websecure ──> router app (tls) ──> hsts@file ─┼─plain HTTP──> app:80
                   │        ▲ certificate from dynamic/tls.yml                 │
                   └────────┴──────────────────────────────────────────────────┘
```

TLS termination: Traefik decrypts, the app only ever sees plain HTTP.

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | `certgen` (one-shot), Traefik, `app` |
| `traefik.yml` | **Static** config as a file: entrypoints with HTTP→HTTPS redirect, providers |
| `dynamic/tls.yml` | **Dynamic** config: certificate, default certificate, TLS options |
| `dynamic/middlewares.yml` | **Dynamic** config: `hsts` middleware, used from a Docker label as `hsts@file` |
| `certs/` | Created on first run. Never commit private keys. |
| `verify.sh` | Checks redirect, certificate, TLS version, HTTP/2, HSTS |

## Run

```sh
docker compose up -d
curl -I http://localhost:8080/page
curl --cacert certs/server.crt https://localhost:8443/
```

`certgen` runs before Traefik (`condition: service_completed_successfully`) and writes a self-signed certificate valid for `localhost` and `127.0.0.1`, exactly as in the [Nginx TLS usecase](../../../nginx/usecases/04-tls/).

A browser will show a warning at <https://localhost:8443> because nobody it trusts signed this certificate. That is expected for self-signed certs.

## Walkthrough

### Static config as a file

Usecases 01–03 passed static config as CLI flags. This one mounts `traefik.yml` at `/etc/traefik/traefik.yml` and starts Traefik with no flags. Both styles are equivalent; a file is easier to read once there is nested config like redirections. Do not mix them: if Traefik finds the file, it ignores CLI flags (see [config anatomy](../../docs/03-config-anatomy.md#static-configuration)).

### Two entrypoints and the redirect

```yaml
entryPoints:
  web:
    address: ":80"
    http:
      redirections:
        entryPoint:
          to: websecure
          scheme: https
          permanent: true
  websecure:
    address: ":8443"
```

Every request arriving on `web` is redirected to the `websecure` entrypoint, whatever its host or path. Traefik implements this as an internal router with a very high priority, so no router of yours on `web` will ever see a request. `permanent: true` gives a `301` for `GET` requests.

The port in the `Location` header comes from the **target entrypoint's address**. That is why `websecure` listens on `:8443` inside the container and is published as `8443:8443`: the redirect then points to `https://localhost:8443/page`, which works from the host. With the usual `:443` inside and `8443:443` outside, the redirect would point to `https://localhost/page` (port 443 is omitted) and fail on your machine. In production you use 80 and 443 everywhere and the problem does not exist.

```sh
curl -sI http://localhost:8080/page | grep -iE '^HTTP|^location'
```

```
HTTP/1.1 301 Moved Permanently
Location: https://localhost:8443/page
```

Compare with Nginx, which needed a whole extra `server` block for the redirect. The alternative in Traefik is a `redirectScheme` middleware on individual routers; the entrypoint redirect is simpler and covers everything.

### The router: `tls=true`

```yaml
- "traefik.http.routers.app.entrypoints=websecure"
- "traefik.http.routers.app.tls=true"
```

A router only serves HTTPS if it has TLS enabled. `tls=true` with no further options means "use whatever certificate in the TLS store matches the requested host name". Without it, the router would be on the HTTPS port but never match: a classic `404` cause.

To enable TLS for every router on an entrypoint at once, set it on the entrypoint instead (`websecure.http.tls: {}` in `traefik.yml`).

### Certificates: file provider

```yaml
# dynamic/tls.yml
tls:
  certificates:
    - certFile: /certs/server.crt
      keyFile: /certs/server.key
  stores:
    default:
      defaultCertificate:
        certFile: /certs/server.crt
        keyFile: /certs/server.key
  options:
    default:
      minVersion: VersionTLS12
```

- `certificates`: the pool Traefik picks from, by matching the requested host name (SNI) against each certificate's names. You can list many; Traefik chooses per request.
- `defaultCertificate`: served when nothing matches (for example a client that sends no SNI). Without it, Traefik serves a self-generated certificate named `TRAEFIK DEFAULT CERT`. If you ever see that name in a browser, Traefik had no certificate for the host.
- `options.default`: TLS settings for every router that does not choose other options. Traefik's defaults are already reasonable (TLS 1.2 minimum, modern ciphers); this makes them visible.

Certificates and TLS options can **only** be configured in the file provider (or obtained by a certificate resolver), never in Docker labels. That is the main reason this usecase has a file provider at all.

The file provider watches `dynamic/`. Replace the certificate files and Traefik picks up the change without a restart. (Contrast with Nginx, which needs a reload.)

### Cross-provider reference: `hsts@file`

```yaml
# dynamic/middlewares.yml
http:
  middlewares:
    hsts:
      headers:
        stsSeconds: 300
```

```yaml
# label on app
- "traefik.http.routers.app.middlewares=hsts@file"
```

The router lives in the `docker` provider, the middleware in the `file` provider. Without the `@file` suffix Traefik would look for `hsts@docker`, report that the middleware does not exist, and disable the router entirely. Defining shared policies (security headers, auth) once in a file and referencing them from many containers is a common pattern.

### HSTS

`stsSeconds: 300` adds `Strict-Transport-Security: max-age=300`: for the next 300 seconds the browser will never use plain HTTP for this host, even if the user types `http://`.

**Warning.** Browsers remember HSTS per host name, for all ports. A long `max-age` on `localhost` can break every other `http://localhost` project you run. That is why this usecase uses 5 minutes. In production, start low, then raise to `31536000` (1 year) once you are sure HTTPS works everywhere on the domain. The middleware only adds the header to HTTPS responses.

### HTTP/2 and forwarded headers

Nothing to configure: Traefik offers HTTP/2 on TLS entrypoints by default, and tells the app the original scheme with `X-Forwarded-Proto: https`.

## Verify

```sh
./verify.sh
```

Inspect the certificate and what Traefik negotiates:

```sh
openssl x509 -in certs/server.crt -noout -subject -dates -ext subjectAltName
curl -v --cacert certs/server.crt https://localhost:8443 2>&1 | grep -E 'SSL connection|subject|expire|ALPN'
```

## Real certificates (production)

Self-signed is for learning only. For a public domain, Traefik gets and renews Let's Encrypt certificates itself through a **certificate resolver** (ACME). No Certbot, no cron job.

Static config (`traefik.yml`):

```yaml
entryPoints:
  web:
    address: ":80"
    http:
      redirections:
        entryPoint:
          to: websecure
          scheme: https
  websecure:
    address: ":443"

certificatesResolvers:
  le:                                   # any name; routers refer to it
    acme:
      email: you@example.com            # expiry and account notices
      storage: /letsencrypt/acme.json   # certificates + account key: persist it on a volume
      # Uncomment while testing, to avoid Let's Encrypt's production rate limits:
      # caServer: https://acme-staging-v02.api.letsencrypt.org/directory
      httpChallenge:
        entryPoint: web                 # Let's Encrypt calls http://<domain>/.well-known/acme-challenge/...
```

Labels on the app:

```yaml
- "traefik.http.routers.app.rule=Host(`example.com`)"
- "traefik.http.routers.app.entrypoints=websecure"
- "traefik.http.routers.app.tls.certresolver=le"
```

When the router appears, Traefik requests a certificate for the host in its rule and renews it automatically before it expires. Requirements and pitfalls:

- DNS for `example.com` must point to this server, and port **80** must be reachable from the internet for the HTTP challenge. (The challenge request is answered even though `web` redirects everything else.)
- `acme.json` must be on a persistent volume and have permissions `600`, or Traefik refuses to use it. Losing it means re-issuing every certificate, which can hit rate limits.
- Other challenge types: `tlsChallenge` (only port 443 needed) and `dnsChallenge` (needed for wildcard certificates like `*.example.com`, works without any open port, needs API credentials for your DNS provider).
- Use the staging `caServer` until everything works. Staging certificates are not trusted by browsers, but the limits are much higher.

## Gotchas

- Private keys must not be world-readable and must never be committed. `certs/` is in `.gitignore`.
- A router on `websecure` without `tls=true` (or a `certresolver`) never matches HTTPS requests. Result: `404`.
- Missing `@file` on a cross-provider middleware disables the router. Result: `404`, with the error visible in the dashboard.
- For real certificates, the certificate file must contain the full chain (your certificate, then intermediates). Let's Encrypt via a resolver handles that for you.
- The insecure dashboard on 8081 is plain HTTP and unauthenticated. In production, remove `api.insecure` and route `api@internal` through `websecure` with auth (see [operations](../../docs/04-operations.md#secure-dashboard-production)).

## Try next

- Change `permanent: true` to `false` and compare the status code (`curl -sI http://localhost:8080`).
- Add `maxVersion: VersionTLS12` to `options.default` in `dynamic/tls.yml` (no restart needed) and check what `curl -v` negotiates.
- Remove `@file` from the middleware label, `docker compose up -d app`, and look at the router in the dashboard. Put it back.
- Comment out `tls.stores` and request `https://127.0.0.1:8443` with `curl -vk`: which certificate do you get, and why? (curl sends no SNI for IP addresses.)

## Clean up

```sh
docker compose down
rm -rf certs
```

On Linux, `certs/` is created by the container and owned by root. If `rm` says `Permission denied`:

```sh
docker run --rm -v "$PWD:/w" alpine rm -rf /w/certs
```
