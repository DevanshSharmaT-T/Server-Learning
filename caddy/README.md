# Caddy

> Web server and reverse proxy with automatic HTTPS, configured with a short, readable Caddyfile.

## What is it?

Caddy is a web server written in Go. Like [Nginx](../nginx/), it listens for HTTP requests and decides what to do with them: serve a file, forward the request to another server, or answer directly.

Its headline feature is **automatic HTTPS**. Give Caddy a domain name and it gets a certificate from Let's Encrypt (or ZeroSSL), renews it before it expires, and redirects HTTP to HTTPS, with no extra configuration. For `localhost` and internal names it signs certificates with its own local certificate authority instead.

Caddy ships as a single binary with no dependencies. Its native config format is JSON, managed through a built-in admin API, but almost everyone writes a **Caddyfile**: a short text format that Caddy converts to JSON for you.

## Why use it?

- HTTPS with no certbot, no cron job, no certificate files to manage
- A reverse proxy in front of one or many apps, in a few lines of config
- Load balancing with active and passive health checks built in (no paid edition needed)
- Static file hosting with compression, custom error pages, and directory listings
- Config can be changed at runtime through the admin API, with zero-downtime reloads

## Caddy vs Nginx

| | Caddy | [Nginx](../nginx/) |
| --- | --- | --- |
| HTTPS | Automatic: obtains and renews certificates itself | Manual: you provide certificate files (usually with certbot) |
| Config | Caddyfile (short) or JSON | `nginx.conf` blocks and directives |
| Reverse proxy headers | `X-Forwarded-*` and original `Host` sent by default | You add each `proxy_set_header` yourself |
| Active health checks | Built in | Only in the paid Nginx Plus |
| Runtime config changes | Admin API (`:2019`) | Edit file, then reload |
| Extensions | Go modules compiled into the binary (`xcaddy`) | C modules, Lua (OpenResty) |
| Maturity / ecosystem | Younger, smaller ecosystem | Huge: almost every guide and tool assumes Nginx |

## When NOT to use it

- Your team already runs Nginx well and needs its huge ecosystem of guides, modules, and tuning knowledge: stay with [Nginx](../nginx/)
- You need routing that updates itself from Docker or Kubernetes labels: [Traefik](https://traefik.io/) fits better
- You need advanced TCP load balancing: [HAProxy](https://www.haproxy.org/). Caddy's core is HTTP; raw TCP needs a third-party plugin.
- Your environment forbids a server that contacts the internet to get certificates: possible with Caddy (`auto_https off` or your own certs), but then you lose its main advantage

## 5-minute quick start

```sh
docker run --rm -p 8080:80 caddy:2-alpine
```

In another terminal:

```sh
curl http://localhost:8080
```

You get Caddy's default welcome page. The image ships a small Caddyfile that serves it from `/usr/share/caddy`. Press `Ctrl+C` to stop.

Now proxy to something instead, with no Caddyfile at all:

```sh
docker network create demo
docker run -d --rm --name app --network demo traefik/whoami
docker run --rm -p 8080:80 --network demo caddy:2-alpine caddy reverse-proxy --from :80 --to app:80
```

`curl http://localhost:8080` now shows the request as the app received it. Stop with `Ctrl+C`, then `docker rm -f app && docker network rm demo`.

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
| 8 | [Lab 02 — Path not stripped](labs/02-path-not-stripped/) | 🟡 |
| 9 | [Usecase 03 — Load balancing](usecases/03-load-balancing/) | 🟡 |
| 10 | [Lab 03 — Directive order](labs/03-directive-order/) | 🟡 |
| 11 | [Usecase 04 — Automatic HTTPS](usecases/04-automatic-https/) | 🟡 |
| 12 | [Troubleshooting](docs/05-troubleshooting.md) | 🔴 |

## Usecases

| # | Usecase | Level |
| --- | --- | --- |
| 01 | [Static site](usecases/01-static-site/) | 🟢 |
| 02 | [Reverse proxy](usecases/02-reverse-proxy/) | 🟢 |
| 03 | [Load balancing](usecases/03-load-balancing/) | 🟡 |
| 04 | [Automatic HTTPS](usecases/04-automatic-https/) | 🟡 |

Planned: rate limiting (plugin), basic auth, WebSockets, multiple sites, snippets and `import`, admin API config changes, custom builds with `xcaddy`.

## Labs

| # | Lab | Level |
| --- | --- | --- |
| 01 | [Config won't load](labs/01-config-wont-load/) | 🟢 |
| 02 | [Path not stripped](labs/02-path-not-stripped/) | 🟡 |
| 03 | [Directive order](labs/03-directive-order/) | 🟡 |

See also: [cheatsheet](cheatsheet.md) · [resources](resources.md)
