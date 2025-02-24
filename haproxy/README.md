# HAProxy

> Fast, reliable TCP and HTTP load balancer and reverse proxy, with active health checks and deep runtime visibility.

## What is it?

HAProxy ("High Availability Proxy") sits between clients and your servers. It accepts connections, decides which backend server should handle each one, forwards the traffic, and passes the answer back.

It does one job and does it extremely well: **moving traffic to healthy servers**. It does not serve files from disk and does not run application code. It load-balances plain TCP (databases, mail, anything) as well as HTTP, constantly checks whether each server is healthy, and exposes detailed live statistics about every connection.

It is event-driven and multi-threaded, so a single HAProxy process handles tens of thousands of connections with little memory. It is the load balancer behind many large sites and is built into many cloud and Kubernetes products.

## Why use it?

- Spread traffic across several app instances, with many balancing algorithms (round robin, least connections, hashing, weights)
- **Active health checks** for free: HAProxy polls every server and removes broken ones before users notice
- Route requests by path, host, header, client IP, or almost anything else, using ACLs
- Load-balance non-HTTP traffic (PostgreSQL, Redis, MQTT, SMTP) in TCP mode
- Terminate TLS and talk plain HTTP to backends
- Change server state at runtime (drain, disable, re-weight) without a reload, through the Runtime API
- Built-in stats page and very detailed logs that show exactly where time was spent

## HAProxy vs Nginx

Both are excellent reverse proxies and overlap a lot. The difference is focus. See the [Nginx section](../nginx/) of this repo for comparison.

| | HAProxy | [Nginx](../nginx/) |
| --- | --- | --- |
| Main job | Load balancer / proxy | Web server that can also proxy |
| Serve static files | No | Yes, very fast |
| Active health checks | Yes, built in | Only in paid Nginx Plus (open source has passive checks) |
| TCP (L4) load balancing | First-class | Yes (`stream` module), fewer features |
| Live stats and runtime changes | Stats page + Runtime API | `stub_status` (basic counters) |
| Logs | One line per request with timers and termination state | Configurable access + error logs |
| Config style | Flat sections: `frontend`, `backend` | Nested blocks: `server { location { } }` |

## When NOT to use it

- You need to serve static files or a single-page app: use [Nginx](../nginx/) or [Caddy](https://caddyserver.com/)
- You want automatic Let's Encrypt HTTPS with almost zero config: [Caddy](https://caddyserver.com/) is simpler
- You want routing configured from Docker/Kubernetes labels: [Traefik](https://traefik.io/) fits better
- You have one backend and simple needs, and already run Nginx: adding HAProxy adds a moving part for little gain

## 5-minute quick start

HAProxy's Docker image ships **without** a config, so you write a tiny one first.

```sh
mkdir haproxy-quickstart && cd haproxy-quickstart

cat > haproxy.cfg <<'EOF'
defaults
    mode http
    timeout connect 5s
    timeout client  30s
    timeout server  30s

frontend web
    bind :8080
    default_backend app

backend app
    server app1 app:80
EOF

docker network create quickstart
docker run -d --name app --network quickstart traefik/whoami
docker run --rm --name haproxy --network quickstart -p 8080:8080 \
  -v "$PWD/haproxy.cfg:/usr/local/etc/haproxy/haproxy.cfg:ro" \
  haproxy:lts-alpine
```

In another terminal:

```sh
curl http://localhost:8080
```

You get the request echoed back by the `whoami` app, starting with `Hostname:`. Press `Ctrl+C` to stop HAProxy, then clean up:

```sh
docker rm -f app && docker network rm quickstart
```

## Learning path

| Step | Read / run | Level |
| --- | --- | --- |
| 1 | [Install](docs/01-install.md) | 🟢 |
| 2 | [Core concepts](docs/02-core-concepts.md) | 🟢 |
| 3 | [Config anatomy](docs/03-config-anatomy.md) | 🟢 |
| 4 | [Usecase 01 — HTTP reverse proxy](usecases/01-http-reverse-proxy/) | 🟢 |
| 5 | [Lab 01 — Config won't load](labs/01-config-wont-load/) | 🟢 |
| 6 | [Operations](docs/04-operations.md) | 🟡 |
| 7 | [Usecase 02 — Load balancing and health checks](usecases/02-load-balancing-health-checks/) | 🟡 |
| 8 | [Lab 02 — All servers down](labs/02-all-servers-down/) | 🟡 |
| 9 | [Usecase 03 — ACL routing and stats](usecases/03-acl-routing-stats/) | 🟡 |
| 10 | [Lab 03 — ACL order](labs/03-acl-order/) | 🟡 |
| 11 | [Usecase 04 — TLS termination](usecases/04-tls-termination/) | 🟡 |
| 12 | [Troubleshooting](docs/05-troubleshooting.md) | 🔴 |

## Usecases

| # | Usecase | Level |
| --- | --- | --- |
| 01 | [HTTP reverse proxy](usecases/01-http-reverse-proxy/) | 🟢 |
| 02 | [Load balancing and health checks](usecases/02-load-balancing-health-checks/) | 🟡 |
| 03 | [ACL routing and stats page](usecases/03-acl-routing-stats/) | 🟡 |
| 04 | [TLS termination](usecases/04-tls-termination/) | 🟡 |

Planned: TCP mode (PostgreSQL / Redis), rate limiting with stick tables, PROXY protocol, blue-green deploys with the Runtime API, Prometheus metrics.

## Labs

| # | Lab | Level |
| --- | --- | --- |
| 01 | [Config won't load](labs/01-config-wont-load/) | 🟢 |
| 02 | [All servers down (503)](labs/02-all-servers-down/) | 🟡 |
| 03 | [ACL order](labs/03-acl-order/) | 🟡 |

See also: [cheatsheet](cheatsheet.md) · [resources](resources.md)
