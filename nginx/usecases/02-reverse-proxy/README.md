# 02 — Reverse Proxy

**Level:** 🟢 Beginner · **Time:** ~15 min

## Goal

Put Nginx in front of an application so `/api/*` requests are forwarded to it, while the app itself is never exposed to the outside.

## Diagram

```
                      ┌─ Docker network ─────────────────┐
curl :8080/api/users ─┼─> nginx:80 ──GET /users──> app:80 │
                      └───────────────────────────────────┘
```

The backend is [`traefik/whoami`](https://github.com/traefik/whoami): it replies with the exact request it received. Perfect for seeing what a proxy changes.

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | Starts Nginx and the `app` backend |
| `nginx.conf` | Proxy rules |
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
Host: localhost
X-Forwarded-For: 172.18.0.1
X-Forwarded-Proto: http
X-Real-Ip: 172.18.0.1
```

## Walkthrough

### `proxy_pass`

```nginx
location /api/ {
    proxy_pass http://app:80/;
```

- `app` is the Docker Compose service name. Compose provides DNS for it on the shared network.
- `:80` is the port the app listens on **inside its container**. No `ports:` mapping is needed for Nginx to reach it.
- The trailing `/` is a URI part. When `proxy_pass` has a URI, the matched `location` prefix (`/api/`) is replaced by it. So `/api/users` becomes `/users`.

| `location` | `proxy_pass` | Request | Backend receives |
| --- | --- | --- | --- |
| `/api/` | `http://app` | `/api/users` | `/api/users` |
| `/api/` | `http://app/` | `/api/users` | `/users` |
| `/api/` | `http://app/v2/` | `/api/users` | `/v2/users` |

### Forwarded headers

The app now talks to Nginx, not the client. Without help it would think every request comes from Nginx's IP and is for host `app`.

| Header | Value | Why the app needs it |
| --- | --- | --- |
| `Host` | `$host` | Build correct absolute URLs, pick the right tenant/site |
| `X-Real-IP` | `$remote_addr` | Client IP for logs, rate limits |
| `X-Forwarded-For` | `$proxy_add_x_forwarded_for` | Full chain if there are several proxies |
| `X-Forwarded-Proto` | `$scheme` | Know the client used `https` (matters once TLS is added in usecase 04) |

Apps must be configured to trust these headers **only** from the proxy. Otherwise a client can send a fake `X-Forwarded-For`.

### Timeouts

```nginx
proxy_connect_timeout 5s;   # give up connecting to the app after 5s -> 502/504
proxy_read_timeout    30s;  # app must send response within 30s     -> 504
```

Defaults are 60s each. Shorter connect timeouts fail fast when the app is down.

## Verify

```sh
./verify.sh
```

Watch the request flow live in two terminals:

```sh
docker compose logs -f nginx
curl http://localhost:8080/api/hello
```

## Gotchas

- `proxy_set_header` in a `location` replaces **all** `proxy_set_header` lines from the `server` level, not just the same header.
- Stop the app (`docker compose stop app`) and request `/api/`: you get `502 Bad Gateway`. That is the most common proxy error. See [Lab 02](../../labs/02-bad-gateway/).
- Nginx resolves `app` once at startup. If the app container is recreated with a new IP, reload Nginx.

## Try next

- Remove the trailing `/` from `proxy_pass` and check what path the app receives.
- Comment out the `proxy_set_header Host` line, reload, and compare the `Host:` line.
- Add a second location `/admin/` that proxies to the same app but adds `proxy_set_header X-Admin true;`.

## Clean up

```sh
docker compose down
```
