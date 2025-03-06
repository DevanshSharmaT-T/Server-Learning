# Traefik

> Cloud-native reverse proxy and load balancer that configures itself from Docker labels, Kubernetes objects, and files.

## What is it?

Traefik (pronounced "traffic") is a reverse proxy: it receives HTTP requests and forwards each one to the right backend. In that respect it does the same job as [Nginx](../nginx/) in proxy mode.

The difference is where its routing rules come from. With Nginx you write a config file listing every backend and reload when it changes. Traefik instead **watches** your infrastructure: it asks the Docker daemon (or Kubernetes, Consul, a folder of YAML files, ...) which containers exist, reads routing rules from their labels, and updates itself the moment a container starts or stops. No reload, no restart.

Traefik is written in Go and ships as a single binary or a small Docker image. It has a built-in dashboard, built-in Let's Encrypt support, active health checks, and Prometheus metrics.

## Why use it?

- Route traffic to containers that come and go without touching a central config file
- Keep each app's routing next to the app itself (labels in its `docker-compose.yml`)
- Get HTTPS certificates from Let's Encrypt automatically, including renewal
- Load balance with active health checks and sticky sessions out of the box
- Add auth, rate limiting, header rewriting and path rewriting as reusable "middlewares"
- See every route, service and error in a live dashboard

## When NOT to use it

- You mostly serve static files: [Nginx](../nginx/) or [Caddy](https://caddyserver.com/) are simpler and faster at it. Traefik cannot serve files from disk at all.
- Your backends are a fixed list that rarely changes: a plain [Nginx](../nginx/) config is easier to read and review than labels scattered across many files.
- You need very fine-grained proxy tuning (caching, complex rewrites, buffering control): Nginx or [HAProxy](https://www.haproxy.org/) give you more knobs.
- You are not comfortable giving a proxy access to the Docker socket. Traefik's Docker provider needs it, and that access is root-equivalent on the host (see [Core concepts](docs/02-core-concepts.md#the-docker-socket-warning)).

### Traefik vs Nginx at a glance

| | Nginx | Traefik |
| --- | --- | --- |
| Where routes live | Central config file | Labels on each container, or files, or Kubernetes objects |
| Adding a backend | Edit config, `nginx -s reload` | Start the container, Traefik notices |
| Serves static files | Yes, very fast | No |
| Let's Encrypt | External tool (Certbot) | Built in |
| Active health checks | Nginx Plus only | Built in |
| Dashboard | No (only `stub_status`) | Built in |
| Config language | Nginx's own directives | YAML/TOML, CLI flags, labels |

## 5-minute quick start

Start Traefik with the Docker provider and its dashboard (local only, see the warning in [usecase 01](usecases/01-docker-labels-routing/)):

```sh
docker run --rm --name traefik -p 8080:80 -p 8081:8080 \
  -v /var/run/docker.sock:/var/run/docker.sock:ro \
  traefik:v3.6 \
  --entrypoints.web.address=:80 \
  --providers.docker=true \
  --api.insecure=true
```

In another terminal, start a backend with one routing label:

```sh
docker run --rm -d --name whoami \
  -l 'traefik.http.routers.whoami.rule=Host(`whoami.localhost`)' \
  traefik/whoami

curl -H 'Host: whoami.localhost' http://localhost:8080
```

You get the request echoed back by `whoami`, starting with `Hostname: ...`. Traefik found the container by itself. Open <http://localhost:8081/dashboard/> to see the router it created.

Stop the backend (`docker rm -f whoami`) and repeat the `curl`: you now get `404 page not found`, because the route disappeared with the container. Press `Ctrl+C` in the first terminal to stop Traefik.

## Learning path

| Step | Read / run | Level |
| --- | --- | --- |
| 1 | [Install](docs/01-install.md) | 🟢 |
| 2 | [Core concepts](docs/02-core-concepts.md) | 🟢 |
| 3 | [Config anatomy](docs/03-config-anatomy.md) | 🟢 |
| 4 | [Usecase 01 — Docker labels routing](usecases/01-docker-labels-routing/) | 🟢 |
| 5 | [Lab 01 — Service not found](labs/01-service-not-found/) | 🟢 |
| 6 | [Operations](docs/04-operations.md) | 🟡 |
| 7 | [Usecase 02 — Load balancing](usecases/02-load-balancing/) | 🟡 |
| 8 | [Lab 02 — Wrong port](labs/02-wrong-port/) | 🟡 |
| 9 | [Usecase 03 — Middlewares](usecases/03-middlewares/) | 🟡 |
| 10 | [Lab 03 — Prefix not stripped](labs/03-prefix-not-stripped/) | 🟡 |
| 11 | [Usecase 04 — TLS / HTTPS](usecases/04-tls/) | 🟡 |
| 12 | [Troubleshooting](docs/05-troubleshooting.md) | 🔴 |

## Usecases

| # | Usecase | Level |
| --- | --- | --- |
| 01 | [Docker labels routing](usecases/01-docker-labels-routing/) | 🟢 |
| 02 | [Load balancing](usecases/02-load-balancing/) | 🟡 |
| 03 | [Middlewares](usecases/03-middlewares/) | 🟡 |
| 04 | [TLS / HTTPS](usecases/04-tls/) | 🟡 |

Planned: Let's Encrypt with a real domain, socket proxy, file provider only (no Docker), TCP routing, Prometheus + Grafana metrics, canary releases with weighted services.

## Labs

| # | Lab | Level |
| --- | --- | --- |
| 01 | [Service not found](labs/01-service-not-found/) | 🟢 |
| 02 | [Wrong port](labs/02-wrong-port/) | 🟡 |
| 03 | [Prefix not stripped](labs/03-prefix-not-stripped/) | 🟡 |

See also: [cheatsheet](cheatsheet.md) · [resources](resources.md)
