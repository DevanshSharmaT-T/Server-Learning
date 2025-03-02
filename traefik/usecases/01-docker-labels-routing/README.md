# 01 — Docker Labels Routing

**Level:** 🟢 Beginner · **Time:** ~15 min

## Goal

Run Traefik with the Docker provider and route requests to two containers, one by host name and one by path, using only labels on those containers. Then explore what Traefik built in its dashboard.

## Diagram

```
                                   ┌─ Docker network ──────────────────────────────┐
curl -H 'Host: site.localhost' ────┼─> traefik:80 ──Host(`site.localhost`)──> site:80
curl localhost:8080/api/users  ────┼─> traefik:80 ──Host(`localhost`)        ──> api:80
                                   │                 && PathPrefix(`/api`)          │
browser localhost:8081/dashboard/ ─┼─> traefik:8080 (dashboard, local only)         │
                                   │       ▲                                        │
                                   │       └── reads labels via /var/run/docker.sock│
                                   └────────────────────────────────────────────────┘
```

Both backends are [`traefik/whoami`](https://github.com/traefik/whoami): they reply with the exact request they received, so you can see what Traefik changes.

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | Traefik (static config as CLI flags) and two backends (dynamic config as labels) |
| `verify.sh` | Checks routing, forwarded headers, 404s, dashboard and API |

## Run

```sh
docker compose up -d
curl -H 'Host: site.localhost' http://localhost:8080/
curl http://localhost:8080/api/users
```

Output of the second request (abridged):

```
Hostname: api
GET /api/users HTTP/1.1
Host: localhost:8080
X-Forwarded-For: 172.18.0.1
X-Forwarded-Host: localhost:8080
X-Forwarded-Port: 8080
X-Forwarded-Proto: http
X-Forwarded-Server: 3f2a1b...
X-Real-Ip: 172.18.0.1
```

Most current curl versions resolve any `*.localhost` name to `127.0.0.1` on their own, so `curl http://site.localhost:8080/` works too. Browsers do the same. The `-H 'Host: ...'` form works everywhere.

Open the dashboard at <http://localhost:8081/dashboard/> (keep the trailing `/`). Under **HTTP → Routers** you see `site@docker` and `api@docker`.

## Walkthrough

### Static config: the Traefik container

```yaml
command:
  - --entrypoints.web.address=:80
  - --providers.docker=true
  - --providers.docker.exposedbydefault=false
  - --api.insecure=true
```

- `entrypoints.web.address=:80` creates an entrypoint called `web`. The name is yours; routers refer to it.
- `providers.docker=true` makes Traefik watch the Docker daemon. It needs the socket mounted (below).
- `exposedbydefault=false` means: ignore every container unless it has `traefik.enable=true`. Without it, Traefik would also route containers you never meant to publish.
- `api.insecure=true` serves the dashboard and API on a separate entrypoint named `traefik`, port `8080` inside the container, **with no authentication**. We publish it as host port `8081`. This is fine on your laptop and dangerous anywhere else. See [operations](../../docs/04-operations.md#secure-dashboard-production) for the secure setup.

These are **static** settings: Traefik reads them once at startup.

### The Docker socket

```yaml
volumes:
  - /var/run/docker.sock:/var/run/docker.sock:ro
```

This is how Traefik sees containers and their labels. Be clear about what it means: **anything that can use the Docker socket can control the Docker daemon, and therefore the host, as root.** `:ro` does not change that. If Traefik were compromised, the attacker would own the machine.

For learning that is an acceptable trade-off. In production, put a socket proxy in between that only allows the read-only calls Traefik needs. See [core concepts](../../docs/02-core-concepts.md#the-docker-socket-warning).

### Dynamic config: labels on the backends

```yaml
site:
  labels:
    - "traefik.enable=true"
    - "traefik.http.routers.site.rule=Host(`site.localhost`)"
    - "traefik.http.routers.site.entrypoints=web"
    - "traefik.http.services.site.loadbalancer.server.port=80"
```

| Label | Meaning |
| --- | --- |
| `traefik.enable=true` | Opt this container in (needed because of `exposedbydefault=false`) |
| `routers.site.rule` | Create a router named `site` matching requests whose `Host` is `site.localhost` |
| `routers.site.entrypoints` | Only on the `web` entrypoint |
| `services.site.loadbalancer.server.port` | Create a service named `site` that sends traffic to this container's port 80 |

The router has no `service=` label: when a container defines exactly one service, its routers use it automatically.

Rule values are written in **backticks**. The whole label is in double quotes so YAML leaves the backticks and `&&` alone.

### Two ways to route

```
Host(`site.localhost`)                    # by host name
Host(`localhost`) && PathPrefix(`/api`)   # by host name and path
```

`Host` ignores the port, so `Host: localhost:8080` matches `` Host(`localhost`) ``. `PathPrefix` matches every path starting with `/api`, including `/api`, `/api/users` and also `/apiary`.

Notice the backend receives `/api/users`, **not** `/users`. Traefik never changes the path on its own. [Usecase 03](../03-middlewares/) strips the prefix with a middleware.

### Names: `site@docker`

In the dashboard and API every object has a provider suffix: `site@docker`, `api@docker`. You also see `api@internal`: that is Traefik's own dashboard/API service, unrelated to our `api` container. The suffix keeps them apart.

If we had not named the router and service in the labels, Traefik would have generated names from the Compose service and project, such as `site-01-docker-labels-routing`. Naming them yourself keeps labels short and readable.

### Forwarded headers

Unlike Nginx, Traefik sets these by default, nothing to configure:

| Header | Value |
| --- | --- |
| `Host` | Unchanged from the client (Traefik passes the host header through by default) |
| `X-Forwarded-For` / `X-Real-Ip` | Client IP |
| `X-Forwarded-Proto` | `http` or `https` |
| `X-Forwarded-Host` / `X-Forwarded-Port` | What the client asked for |
| `X-Forwarded-Server` | Hostname of the Traefik container |

If a client sends its own `X-Forwarded-*` headers, Traefik drops them unless the client's IP is listed in the entrypoint's `forwardedHeaders.trustedIPs`. That protects your app from spoofed client IPs.

### Not found

```sh
curl -i -H 'Host: nope.localhost' http://localhost:8080/
```

```
HTTP/1.1 404 Not Found
...
404 page not found
```

No router matched, so Traefik answered itself. This plain-text response is how you recognise a routing problem, as opposed to a 404 from your app.

## Verify

```sh
./verify.sh
```

Watch requests arrive, with the router and backend that served each one:

```sh
docker compose logs -f traefik
curl http://localhost:8080/api/hello
```

Explore the API:

```sh
curl -s localhost:8081/api/http/routers | jq '.[] | {name, rule, status}'
curl -s localhost:8081/api/http/services/site@docker | jq '.loadBalancer.servers'
```

## Gotchas

- Changing a label needs `docker compose up -d` (container recreated). `docker compose restart` keeps the old labels.
- Forgetting `traefik.enable=true` gives a silent `404`: no error anywhere, the container is simply ignored. That is [Lab 01](../../labs/01-service-not-found/).
- Do not add `ports:` to the backends. Traefik reaches them over the Compose network; publishing them would let clients bypass Traefik.
- Without `entrypoints=web`, a router listens on all entrypoints. Always set it explicitly once you have more than one (e.g. HTTP and HTTPS).

## Try next

- Watch dynamic discovery: keep `watch -n1 "curl -s -H 'Host: site.localhost' localhost:8080 | head -1"` running, then `docker compose stop site` and `docker compose start site`.
- Scale the API: `docker compose up -d --scale api=3`, then repeat `curl -s localhost:8080/api/ | grep 'IP: 172'` a few times. Traefik balances across all three containers without any config change. (All replicas share the `api` hostname because of `hostname:`, so compare the container IPs instead.)
- Add a third whoami container with rule `` Host(`localhost`) `` (no path). Request `/api/x` and `/x`: which router wins and why? See [priority](../../docs/03-config-anatomy.md#priority).
- Remove `exposedbydefault=false`, `docker compose up -d`, and look at the routers list: what did Traefik create for containers without labels?

## Clean up

```sh
docker compose down
```
