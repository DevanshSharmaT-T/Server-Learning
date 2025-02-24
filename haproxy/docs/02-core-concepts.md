# Core Concepts

## The big picture

```
                    ┌────────────────── HAProxy ───────────────────┐
                    │                                              │
 browser ─request─> │  frontend web          backend app           │
                    │    bind :8080   ──>      ├─ server app1 ✔    │ ──> app1:80
                    │    ACLs, rules           ├─ server app2 ✔    │ ──> app2:80
                    │                          └─ server app3 ✘    │     app3:80 (failed health check)
                    │                                              │
                    │  health checker ──── polls every server ──── │
                    └──────────────────────────────────────────────┘
```

A **frontend** accepts connections. Rules in the frontend pick a **backend**. The backend picks one **server** from its pool, skipping any server that failed its health checks.

## Frontend, backend, listen

| Section | What it is | Typical content |
| --- | --- | --- |
| `frontend` | The listening side: where clients connect | `bind`, ACLs, `http-request` rules, `use_backend`, `default_backend` |
| `backend` | A pool of servers and how to pick between them | `balance`, health checks, `server` lines |
| `listen` | A frontend and a backend in one section | Handy for simple TCP services and the stats page |

Frontends and backends are separate so that **many frontends can share one backend** and one frontend can send traffic to **many backends**. Nginx mixes these in `server` and `upstream` blocks; HAProxy keeps them flat and explicit.

## Layer 4 vs Layer 7

HAProxy runs every proxy in one of two modes.

| | `mode tcp` (Layer 4) | `mode http` (Layer 7) |
| --- | --- | --- |
| Sees | A stream of bytes, source and destination IP/port | Parsed HTTP: method, path, headers, cookies |
| Routing on | IP, port, TLS SNI | Path, host, headers, cookies, method... |
| Can modify | Nothing in the stream | Headers, paths, status codes, redirects |
| Logs | Bytes, timings | Full request line, status, timings |
| Use for | PostgreSQL, MySQL, Redis, SMTP, TLS passthrough | Web apps and APIs |

```
mode tcp:   client ══ bytes ══> HAProxy ══ same bytes ══> server
mode http:  client ── GET /a ─> HAProxy (parse, rules, rewrite) ── GET /a ─> server
```

A frontend and the backend it uses must be in the same mode. Most configs set `mode http` once in `defaults`.

## Connection model

In HTTP mode, HAProxy has **two separate connections** per request: one with the client, one with the server.

```
client ──conn A──> HAProxy ──conn B──> server
```

- Both sides use keep-alive by default. One client connection can carry many requests, and HAProxy reuses idle server connections for other requests (`http-reuse safe` is the default).
- The client can speak HTTP/2 to HAProxy while HAProxy speaks HTTP/1.1 to the server. HAProxy translates.
- The server sees HAProxy's IP as the source address. That is why you add `option forwardfor` (an `X-Forwarded-For` header) or the PROXY protocol, so the app knows the real client IP.

In TCP mode there is one client connection and one server connection, and HAProxy just copies bytes between them until one side closes.

### Processes and threads

HAProxy runs as **one process with several threads** (one per CPU by default). Each thread runs an event loop (`epoll` on Linux), watching thousands of sockets and only doing work when one has data.

In master-worker mode (`-W`, used by the Docker image and systemd unit), a small **master** process supervises the worker process:

| Process | Job |
| --- | --- |
| **master** | Starts the worker, handles reloads, restarts. Never touches traffic. |
| **worker** | Accepts connections, runs health checks, proxies traffic. |

On reload, the master starts a new worker with the new config. The old worker stops accepting connections and exits when its current connections finish. No dropped requests.

## Health checks

HAProxy can check backend servers in three ways.

| Type | How | Config |
| --- | --- | --- |
| **Active, TCP** | Opens a TCP connection every few seconds. Success = connection accepted. | `server app1 app1:80 check` |
| **Active, HTTP** | Sends a real HTTP request and checks the status code. | `option httpchk GET /health` + `check` |
| **Passive** | Watches real traffic for errors and marks the server down after too many. | `observe layer7 error-limit 10 on-error mark-down` |

Each server has a health state:

```
           `fall` failed checks in a row
     UP  ───────────────────────────────>  DOWN
         <───────────────────────────────
           `rise` successful checks in a row
```

`inter` sets the time between checks. With `inter 2s fall 3 rise 2`, a dead server is removed after about 6 seconds and comes back after about 4 seconds of passing checks.

When **every** server in a backend is DOWN, HAProxy answers `503 Service Unavailable` immediately instead of waiting on a dead server.

Active checks are the big practical difference from open-source Nginx, which only notices failures on real user traffic.

## Key terms

| Term | Meaning |
| --- | --- |
| **section** | A top-level block: `global`, `defaults`, `frontend`, `backend`, `listen`, `resolvers`... Starts with its keyword, ends where the next section starts. No braces. |
| **proxy** | HAProxy's generic word for a frontend, backend or listen section. |
| **bind** | Address and port a frontend listens on: `bind :8080`. |
| **server** | One backend server: `server app1 10.0.0.5:80 check`. |
| **ACL** | A named true/false test on the request: `acl is_api path_beg /api/`. |
| **sample fetch** | A function that extracts data from the request or connection: `path`, `src`, `hdr(host)`. |
| **converter** | A function that transforms a sample: `hdr(host),lower`. |
| **use_backend** | "Send to this backend if this condition is true." First match wins. |
| **stick table** | In-memory key/value table (keyed by IP, cookie...) for stickiness and rate limiting. |
| **Runtime API** | A socket that accepts commands (`show stat`, `disable server`) on the running process. |
| **TLS termination** | HAProxy decrypts HTTPS, then talks plain HTTP to the backend. |
