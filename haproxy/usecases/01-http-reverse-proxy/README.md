# 01 — HTTP Reverse Proxy

**Level:** 🟢 Beginner · **Time:** ~15 min

## Goal

Put HAProxy in front of one application, pass the client's real IP and scheme to it in headers, and keep the application unreachable from outside.

## Diagram

```
                     ┌─ Docker network ───────────────────────────────────┐
curl :8080/anything ─┼─> haproxy:8080 ──> frontend web ──> backend app ──> app:80
                     └────────────────────────────────────────────────────┘
```

The backend is [`traefik/whoami`](https://github.com/traefik/whoami): it replies with the exact request it received. Perfect for seeing what a proxy changes.

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | Starts HAProxy and the `app` backend |
| `haproxy.cfg` | One frontend, one backend, forwarded headers |
| `verify.sh` | Checks it works |

## Run

```sh
docker compose up -d
curl http://localhost:8080/api/users
```

Output (abridged):

```
Hostname: app
GET /api/users HTTP/1.1
Host: localhost:8080
X-Forwarded-For: 172.18.0.1
X-Forwarded-Proto: http
X-Real-Ip: 172.18.0.1
```

## Walkthrough

### `global` and `defaults`

```haproxy
global
    log stdout format raw local0

defaults
    mode http
    log global
    option httplog
    timeout connect 5s
    timeout client  30s
    timeout server  30s
```

- `log stdout` sends log lines to the container's stdout, which is what `docker compose logs` reads. HAProxy has no log files of its own.
- `mode http` makes HAProxy parse HTTP. Without it (the default is `mode tcp`) it would just copy bytes and could not add headers.
- The three timeouts are the minimum every config needs. See [config anatomy](../../docs/03-config-anatomy.md#timeouts).

### `frontend`

```haproxy
frontend web
    bind :8080
    ...
    default_backend app
```

`bind :8080` listens on port 8080 on all interfaces **inside the container**. The official image runs as the unprivileged `haproxy` user, so this repo never binds ports below 1024 inside the container. Compose maps host port 8080 to it.

`default_backend` is where requests go when no `use_backend` rule matches. Here there are no rules, so everything goes to `app`.

### `backend`

```haproxy
backend app
    server app1 app:80 check
```

- `app1` is the server's name inside HAProxy. It appears in logs and on the stats page.
- `app:80` is the address. `app` is the Compose service name, resolved by Docker's DNS **once, at startup**. `80` is the port the app listens on inside its own container, not a host port.
- `check` enables a TCP health check: HAProxy connects every 2 seconds and marks the server DOWN if it cannot.

### Forwarded headers

The app now talks to HAProxy, not to the client. Without help it would think every request comes from HAProxy's IP.

| Config | Header the app receives | Why the app needs it |
| --- | --- | --- |
| `option forwardfor` | `X-Forwarded-For: <client IP>` | Client IP for logs, rate limits, geo |
| `http-request set-header X-Real-IP %[src]` | `X-Real-IP: <client IP>` | Same, under the name some apps expect |
| `http-request set-header X-Forwarded-Proto http` | `X-Forwarded-Proto: http` | Build correct links and redirects (matters once TLS is added in usecase 04) |

`%[src]` inserts the result of the `src` sample fetch (client IP) into the header value. `%[...]` works in most places that take a string.

Two differences from Nginx worth knowing:

- HAProxy forwards the `Host` header **unchanged** (`localhost:8080`). Nginx replaces it with the `proxy_pass` host unless told otherwise.
- HAProxy forwards the path **unchanged** (`/api/users`). There is no automatic prefix stripping; you rewrite paths explicitly with `http-request replace-path` (see usecase 03).

Apps must be configured to trust these headers **only** from the proxy. Otherwise a client can send a fake `X-Forwarded-For`.

### A health endpoint without the app

```haproxy
http-request return status 200 content-type text/plain string "ok" if { path /healthz }
```

`http-request return` builds a response inside HAProxy. `{ path /healthz }` is an anonymous ACL: true when the path is exactly `/healthz`. Load balancers and uptime monitors in front of HAProxy can poll this cheaply.

### Logs

```sh
docker compose logs haproxy
```

```
172.18.0.1:52814 [21/Dec/2026:10:15:32.481] web app/app1 0/0/0/1/1 200 412 - - ---- 1/1/0/0/0 0/0 "GET /api/users HTTP/1.1"
```

`web` is the frontend, `app/app1` the backend and server that answered, `0/0/0/1/1` the timers in milliseconds, `----` means it ended normally. The full format is explained in [operations](../../docs/04-operations.md#reading-an-http-log-line).

## Verify

```sh
./verify.sh
```

Watch the request flow live in two terminals:

```sh
docker compose logs -f haproxy
curl http://localhost:8080/hello
```

## Gotchas

- Stop the app (`docker compose stop app`) and request `/`: after the health check marks it DOWN you get `503 Service Unavailable`, not `502` as with Nginx. HAProxy answers 503 whenever it has no usable server. See [troubleshooting](../../docs/05-troubleshooting.md#503-service-unavailable--no-server-is-available-to-handle-this-request).
- HAProxy resolves `app` once at startup. If the app container is recreated with a new IP, restart HAProxy or use a `resolvers` section (usecase 02).
- `option forwardfor` **appends** to any `X-Forwarded-For` the client sent. That is correct for a chain of proxies, but the app must only trust the last value(s) added by proxies it knows.

## Try next

- Remove `option forwardfor`, run `docker compose restart haproxy`, and check the headers again.
- Add `http-request deny deny_status 403 if { path_beg /admin }` to the frontend, restart, and request `/admin/x`. Which line in the log shows the request never reached the app?
- Add `http-response set-header X-Served-By %[srv_name]` and look at `curl -I http://localhost:8080`.

## Clean up

```sh
docker compose down
```
