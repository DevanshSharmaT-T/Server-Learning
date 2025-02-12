# Core Concepts

## The big picture

```
                    ┌──────────── Nginx ────────────┐
                    │                               │
 browser ─request─> │  master process               │
                    │    ├─ worker  ──> static file │ ──> /usr/share/nginx/html
                    │    ├─ worker  ──> proxy ──────│ ──> app:3000
                    │    └─ worker                  │
                    └───────────────────────────────┘
```

## Master and workers

| Process | Job |
| --- | --- |
| **master** | Runs as root. Reads config, opens ports (80/443 need root), starts and supervises workers. Never handles requests. |
| **worker** | Runs as an unprivileged user (`nginx` or `www-data`). Handles connections. Usually one per CPU core (`worker_processes auto;`). |

See them:

```sh
docker run -d --name demo nginx:stable-alpine
docker exec demo ps aux
docker rm -f demo
```

When you reload config, the master starts new workers with the new config and lets old workers finish their current requests. No dropped connections.

## Event-driven, not thread-per-request

Apache (classic mode) uses one process or thread per connection: 10,000 idle connections means 10,000 threads.

Nginx workers use an event loop (`epoll` on Linux). One worker watches thousands of sockets and only does work when a socket has data. That is why memory use stays flat as connections grow.

Consequence: **anything that blocks a worker blocks all its connections.** Nginx never runs your application code itself; it hands dynamic work to a backend.

## Three roles you will configure

### 1. Web server

Map a URL to a file on disk.

```
GET /css/site.css  ──>  /usr/share/nginx/html/css/site.css
```

### 2. Reverse proxy

Forward the request to another server and pass the response back.

```
GET /api/users  ──>  Nginx  ──>  http://app:3000/users
```

"Reverse" because it acts on behalf of the **server** (a forward proxy acts on behalf of the client, like a corporate proxy).

### 3. Load balancer

A reverse proxy with several backends to choose from.

```
              ┌──> app1
 Nginx  ──────┼──> app2
              └──> app3
```

## Key terms

| Term | Meaning |
| --- | --- |
| **directive** | One setting: `listen 80;`. Always ends with `;`. |
| **block / context** | A directive with `{ }` that contains other directives: `http { }`, `server { }`, `location { }`. |
| **server block** | One virtual host: which port and domain names it answers for. |
| **location block** | Rules for a URL path inside a server block. |
| **upstream** | A named group of backend servers. |
| **root** | Folder that URL paths are appended to. |
| **proxy_pass** | Send the request to a backend. |
| **TLS termination** | Nginx decrypts HTTPS, then talks plain HTTP to the backend. |
