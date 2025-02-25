# 03 — ACL Routing and Stats Page

**Level:** 🟡 Intermediate · **Time:** ~25 min

## Goal

Route requests to different backends by host name and path using ACLs, block a path, and watch everything on HAProxy's stats page and through the Runtime API.

## Diagram

```
                                   frontend web (:8080)
                                   ┌──────────────────────────────────┐
curl ──> HAProxy ─────────────────>│ /internal/*        → 403 (deny)  │
                                   │ Host admin.localhost → backend admin ──> admin
                                   │ /api, /api/*       → backend api ────┬─> api1
                                   │ anything else      → backend web ─┐ └─> api2
                                   └──────────────────────────────────┘ └─> web

browser ──> HAProxy :8404/stats   (frontend stats: live dashboard)
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | HAProxy + `web`, `api1`, `api2`, `admin` backends |
| `haproxy.cfg` | ACLs, routing rules, path rewrite, stats page, Runtime API |
| `verify.sh` | Checks every route, the deny rule and the stats page |

## Run

```sh
docker compose up -d
curl -s localhost:8080/            | grep Hostname    # web
curl -s localhost:8080/api/users   | grep -E 'Hostname|^GET'   # api1 or api2, path /users
curl -s -H 'Host: admin.localhost' localhost:8080/ | grep Hostname   # admin
curl -i localhost:8080/internal/x                     # 403
```

Open the stats page: <http://localhost:8404/stats>

Most systems resolve `*.localhost` to `127.0.0.1`, and recent `curl` versions do it on their own, so this also works:

```sh
curl -s http://admin.localhost:8080/ | grep Hostname
```

## Walkthrough

### ACLs

```haproxy
acl host_admin hdr(host),field(1,:) -i admin.localhost
acl path_api path /api
acl path_api path_beg /api/
acl path_internal path_beg /internal/
```

An ACL is a named true/false test. Declaring it does nothing; it is evaluated when a rule uses it.

- `hdr(host)` fetches the `Host` header. A client on port 8080 sends `admin.localhost:8080`, so `,field(1,:)` (a **converter**) splits on `:` and keeps the first part. `-i` makes the match case-insensitive.
- Two ACLs with the same name are **ORed**. `path_api` is true for exactly `/api` or anything under `/api/`. A plain `path_beg /api` would also catch `/apiary`.

More fetches and match methods: [config anatomy](../../docs/03-config-anatomy.md#acls).

### Routing: first match wins

```haproxy
use_backend admin if host_admin
use_backend api   if path_api
default_backend web
```

HAProxy checks `use_backend` lines **top to bottom** and stops at the first one whose condition is true. Order is the routing policy:

| Request | `host_admin` | `path_api` | Backend |
| --- | --- | --- | --- |
| `Host: localhost:8080`, `/` | false | false | `web` (default) |
| `Host: localhost:8080`, `/api/users` | false | true | `api` |
| `Host: admin.localhost:8080`, `/` | true | false | `admin` |
| `Host: admin.localhost:8080`, `/api/users` | true | true | `admin` (first match) |

Swap the first two lines and the last row goes to `api` instead. Getting this order wrong is one of the most common HAProxy bugs. Practice: [Lab 03](../../labs/03-acl-order/).

### `http-request` rules run first

```haproxy
http-request deny deny_status 403 if path_internal
```

All `http-request` rules in the frontend run **before** any `use_backend`, regardless of where they are written. `deny` ends processing immediately: the request never reaches a backend. HAProxy itself answers, and the log line shows `<NOSRV>` as the server and a termination state starting with `P` (blocked by the proxy).

### Path rewrite in the backend

```haproxy
backend api
    http-request replace-path ^/api/(.*) /\1
```

The API does not know it lives under `/api/`: it expects `/users`. `replace-path` rewrites the path with a regex; `\1` is the first captured group.

It is in the **backend** on purpose. Frontend `http-request` rules run before routing, so a rewrite there would turn `/api/users` into `/users` before `use_backend api if path_api` is checked, and the request would land in `web`. Backend rules run after the backend is chosen.

### Seeing where a request went

```haproxy
http-response set-header X-Backend %[be_name]/%[srv_name]
```

```sh
curl -sI localhost:8080/api/ | grep -i x-backend
```

```
x-backend: api/api1
```

HAProxy sends header names in lowercase over HTTP/1.1. Header names are case-insensitive, so this is valid; some old clients mind, which is what `h1-case-adjust` is for.

### Stats page

```haproxy
frontend stats
    bind :8404
    stats enable
    stats uri /stats
    stats refresh 10s
    no log
```

A separate frontend on its own port, so it never mixes with user traffic and can be firewalled separately. Open <http://localhost:8404/stats>:

- One table per frontend and backend, one row per server.
- **Status** column: `UP`, `DOWN`, `MAINT`, `DRAIN`, with how long it has been in that state.
- **LastChk**: result of the last health check (`L4OK`, `L7OK`, `L4CON` = connection refused...).
- **Sessions**, **Bytes**, **Errors** (`Req`, `Conn`, `Resp`), **Warnings** (`Retr`, `Redis` = retries and redispatches).

The same data as CSV, for scripts:

```sh
curl -s 'localhost:8404/stats;csv' | cut -d, -f1,2,18
```

**Never expose this page without authentication** in real life. Add `stats auth <user>:<password>`, and restrict by IP: `http-request deny unless { src 10.0.0.0/8 }`.

### Runtime API

```haproxy
global
    stats socket ipv4@127.0.0.1:9999 level admin
```

The Runtime API listens on port 9999 inside the container, on localhost only. The official image has no `socat`, but the Alpine variant has BusyBox `nc`:

```sh
docker compose exec haproxy sh -c 'echo "show servers state api" | nc 127.0.0.1 9999'
```

Take `api1` out of rotation without touching the config, as you would before deploying to it:

```sh
docker compose exec haproxy sh -c 'echo "disable server api/api1" | nc 127.0.0.1 9999'
for i in 1 2 3 4; do curl -s localhost:8080/api/ | grep Hostname; done   # only api2
```

Refresh the stats page: `api1` shows `MAINT`. Put it back:

```sh
docker compose exec haproxy sh -c 'echo "enable server api/api1" | nc 127.0.0.1 9999'
```

Runtime API changes are lost on reload or restart. More commands: [operations](../../docs/04-operations.md#runtime-api).

## Verify

```sh
./verify.sh
```

## Gotchas

- `hdr(host) -i admin.localhost` without stripping the port works on port 80/443 (browsers omit the default port) and silently fails on any other port. Test with the port you actually use.
- `acl` lines can be anywhere in the section, but one with a typo in its **name** where it is used (`if path_ap`) is a config error, not a silent false. HAProxy refuses to start and names the unknown ACL.
- An anonymous ACL needs spaces inside the braces: `{ path_beg /api/ }`, not `{path_beg /api/}`.
- If `verify.sh` fails on "both api servers UP" right after the Runtime API demo, you probably left `api1` disabled. `enable server api/api1` or `docker compose restart haproxy`.

## Try next

- Route by HTTP method: send `POST /api/*` to `api2` only, with a new backend and `use_backend api_write if path_api METH_POST` placed **above** the generic `api` rule.
- Add `stats auth admin:secret` and `stats admin if TRUE` to the stats frontend, restart, and use the checkboxes on the page to drain `api2`.
- Put the admin host names in a file and load them with `acl host_admin hdr(host),field(1,:) -i -f /usr/local/etc/haproxy/admin-hosts.lst` (mount the file in Compose).

## Clean up

```sh
docker compose down
```
