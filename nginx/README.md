# Nginx

> High-performance web server, reverse proxy, load balancer, and TLS terminator.

## What is it?

Nginx (pronounced "engine-x") is a program that listens for HTTP requests and decides what to do with them: serve a file from disk, forward the request to another server, or reject it.

It is event-driven: a small number of worker processes each handle thousands of connections at once. That is why it stays fast and light under heavy traffic, and why it sits in front of a large share of the web.

In most real systems Nginx is the **front door**: the first thing a request hits before reaching your application.

## Why use it?

- Serve static files (HTML, CSS, JS, images) very fast
- Put a single public entry point in front of one or many backend apps (reverse proxy)
- Spread traffic across several app instances (load balancing)
- Handle HTTPS so your app does not have to (TLS termination)
- Protect backends: rate limiting, request size limits, timeouts, caching

## When NOT to use it

- You want automatic HTTPS with almost zero config: [Caddy](../caddy/) is simpler
- You need dynamic routing from container labels (Docker/Kubernetes): [Traefik](../traefik/) fits better
- You need advanced TCP load balancing and detailed health checks: [HAProxy](../haproxy/)

## 5-minute quick start

```sh
docker run --rm -p 8080:80 nginx:stable-alpine
```

In another terminal:

```sh
curl http://localhost:8080
```

You get the "Welcome to nginx!" page. Press `Ctrl+C` to stop.

## Learning path

| Step | Read / run | Level |
| --- | --- | --- |
| 1 | [Install](docs/01-install.md) | 🟢 |
| 2 | [Core concepts](docs/02-core-concepts.md) | 🟢 |
| 3 | [Config anatomy](docs/03-config-anatomy.md) | 🟢 |
| 4 | [Usecase 01 — Static site](usecases/01-static-site/) | 🟢 |
| 5 | [Lab 01 — Config won't load](labs/01-config-wont-load/) | 🟢 |
| 6 | [Usecase 02 — Reverse proxy](usecases/02-reverse-proxy/) | 🟢 |
| 7 | [Operations](docs/04-operations.md) | 🟡 |
| 8 | [Lab 02 — 502 Bad Gateway](labs/02-bad-gateway/) | 🟡 |
| 9 | [Usecase 03 — Load balancing](usecases/03-load-balancing/) | 🟡 |
| 10 | [Lab 03 — Wrong path at backend](labs/03-wrong-path/) | 🟡 |
| 11 | [Usecase 04 — TLS / HTTPS](usecases/04-tls/) | 🟡 |
| 12 | [Troubleshooting](docs/05-troubleshooting.md) | 🔴 |

## Usecases

| # | Usecase | Level |
| --- | --- | --- |
| 01 | [Static site](usecases/01-static-site/) | 🟢 |
| 02 | [Reverse proxy](usecases/02-reverse-proxy/) | 🟢 |
| 03 | [Load balancing](usecases/03-load-balancing/) | 🟡 |
| 04 | [TLS / HTTPS](usecases/04-tls/) | 🟡 |

Planned: rate limiting, caching, WebSockets, security headers, gzip, multiple sites (virtual hosts).

## Labs

| # | Lab | Level |
| --- | --- | --- |
| 01 | [Config won't load](labs/01-config-wont-load/) | 🟢 |
| 02 | [502 Bad Gateway](labs/02-bad-gateway/) | 🟡 |
| 03 | [Wrong path at backend](labs/03-wrong-path/) | 🟡 |

See also: [cheatsheet](cheatsheet.md) · [resources](resources.md)
