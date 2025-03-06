# Core Concepts

## The big picture

```
                  ┌──────────────────────────── Traefik ──────────────────────────────┐
                  │                                                                   │
 browser ─:80───> │ entrypoint ──> router ──> middlewares ──> service ───────────────│──> app1:80
                  │  "web"         rule:       stripPrefix,    load balancer          │──> app2:80
                  │                Host(...)   basicAuth ...   (servers, health check)│
                  │                    ▲            ▲              ▲                  │
                  │                    └────────────┴──────────────┘                  │
                  │                        dynamic configuration                      │
                  │                    ┌───────────┴───────────┐                      │
                  │               Docker provider         file provider               │
                  └────────────────────│──────────────────────│───────────────────────┘
                                       │                      │
                              /var/run/docker.sock     dynamic/*.yml
                              (container labels)
```

Read it left to right, the way a request travels:

1. An **entrypoint** accepts the connection on a port.
2. A **router** looks at the request (host, path, headers...) and decides whether it is responsible for it.
3. The router's **middlewares** may change the request or answer it themselves (redirect, 401, 429...).
4. The router hands the request to a **service**, which picks one backend **server** and forwards it.

**Providers** sit underneath: they tell Traefik which routers, middlewares and services exist right now.

## The five building blocks

### Entrypoints

The ports Traefik listens on. Each has a name you choose.

```yaml
entryPoints:
  web:
    address: ":80"
  websecure:
    address: ":443"
```

Entrypoints are **static configuration**: they are read once at startup. Changing one needs a Traefik restart.

### Routers

A router connects an entrypoint to a service. It has:

| Part | Meaning | Example |
| --- | --- | --- |
| `rule` | Which requests it matches | `` Host(`shop.example.com`) && PathPrefix(`/api`) `` |
| `entryPoints` | Which entrypoints it listens on | `web` |
| `middlewares` | What to do to the request on the way | `strip-api,auth` |
| `service` | Where to send it | `shop` |
| `tls` | Serve it over HTTPS | `true` |
| `priority` | Tie-breaker when several rules match | `10` |

If no router matches a request, Traefik answers `404 page not found` itself. That is the most common "it doesn't work" symptom, and it never reaches your app.

### Services

A service is a load balancer in front of one or more **servers** (backend URLs). For Docker containers, Traefik fills the server list automatically: one server per matching container, using the container's IP and port.

```
service "shop"
  ├── http://172.18.0.4:80   (container shop-1)
  └── http://172.18.0.5:80   (container shop-2)
```

Services also hold load-balancing settings: health checks, sticky sessions, and how Traefik talks to the servers.

### Middlewares

Small, reusable request/response processors attached to routers. Some examples:

| Middleware | Does |
| --- | --- |
| `stripPrefix` | `/api/users` becomes `/users` before reaching the backend |
| `basicAuth` | Asks for a username and password |
| `rateLimit` | Answers `429 Too Many Requests` above a request rate |
| `headers` | Adds or removes request/response headers (security headers, CORS) |
| `redirectScheme` | Redirects `http://` to `https://` |
| `chain` | Groups several middlewares under one name |

A middleware is defined once and does nothing until a router lists it in its `middlewares`. Forgetting that step is a classic bug (see [Lab 03](../labs/03-prefix-not-stripped/)).

### Providers

Where dynamic configuration comes from.

| Provider | Reads | Used in this repo |
| --- | --- | --- |
| `docker` | Labels on running containers, via the Docker API | Every usecase |
| `file` | YAML or TOML files on disk | [Usecase 04](../usecases/04-tls/) (certificates, shared middlewares) |
| `kubernetesIngress`, `kubernetesCRD`, `kubernetesGateway` | Kubernetes objects | No |
| `consulCatalog`, `nomad`, `ecs`, ... | Service registries and cloud APIs | No |

You can enable several providers at once. Each object is then known by `name@provider`, e.g. `shop@docker` or `hsts@file`.

## Static vs dynamic configuration

Traefik's configuration is split in two, and mixing them up is the number one source of confusion.

| | Static | Dynamic |
| --- | --- | --- |
| Contains | Entrypoints, providers, API/dashboard, logs, metrics, certificate resolvers | Routers, services, middlewares, TLS certificates |
| Set via | CLI flags **or** `traefik.yml` **or** environment variables (pick one) | Provider data: Docker labels, file provider files, Kubernetes objects |
| When read | Once, at startup | Continuously. Changes apply live. |
| Change needs | Restart Traefik | Nothing. Traefik picks it up. |

A rule of thumb: if it describes **how Traefik itself runs**, it is static. If it describes **how a request is routed**, it is dynamic.

Putting a router into `traefik.yml` (static) does nothing, silently. Putting `entryPoints` into a file provider file does nothing either. Both mistakes are easy to make because the files look alike.

## Dynamic discovery

With the Docker provider, Traefik subscribes to Docker events. When a container starts, stops, or is recreated, Traefik reads its labels again and rebuilds the routing table within about two seconds (the `providersThrottleDuration`, default `2s`, groups bursts of events together).

```
docker compose up -d shop      ──>  router shop@docker appears, traffic flows
docker compose stop shop       ──>  router and service disappear, requests get 404
docker compose up -d --scale shop=3  ──>  service shop gets 3 servers
```

Nobody reloads anything. This is the main reason to pick Traefik.

### What Traefik reads from a container

- **Labels** starting with `traefik.`: routing configuration.
- **IP address** on the network shared with Traefik: the server URL.
- **Exposed ports**: if the container exposes exactly one port, Traefik uses it. With several, it picks the lowest one. If that is wrong, set it explicitly with `traefik.http.services.<name>.loadbalancer.server.port` (see [Lab 02](../labs/02-wrong-port/)).
- **Health status**: if the container has a Docker `HEALTHCHECK`, Traefik ignores it until Docker reports it `healthy`.

### `exposedByDefault`

By default (`exposedByDefault=true`), every container Traefik can see gets a router, even ones with no labels, such as your database admin UI. Every usecase in this repo turns that off:

```
--providers.docker.exposedbydefault=false
```

Then only containers with the label `traefik.enable=true` are routed. Opt-in is the safe default for anything beyond a quick experiment.

### Default names

If a container's labels do not name a router or service, Traefik generates one from the container. For Docker Compose that is `<compose-service>-<project>`, for example `app-01-docker-labels-routing`. That is hard to reference from other labels, so this repo always names routers and services explicitly (`traefik.http.routers.app...`, `traefik.http.services.app...`).

Several containers declaring **the same** service name with **identical** settings are merged: each container becomes one server of that service. That is how replicas and [load balancing](../usecases/02-load-balancing/) work. If the settings differ, Traefik reports a conflict and drops the service.

## The Docker socket warning

The Docker provider talks to the Docker daemon through `/var/run/docker.sock`. Anyone who can talk to that socket can start a privileged container that mounts the host's filesystem. **Socket access is root-equivalent on the host.** Mounting it `:ro` does not change that: `:ro` only stops writes to the socket file itself, not API calls through it.

So if an attacker ever gets code execution inside the Traefik container, they effectively own the host.

For local learning this is acceptable. In production:

- Put a **socket proxy** (for example `tecnativa/docker-socket-proxy` or similar) between Traefik and the daemon. It exposes only the read-only API calls Traefik needs and blocks everything else. Traefik then uses `--providers.docker.endpoint=tcp://socket-proxy:2375` and never mounts the socket.
- Or use the file provider and write routes by hand.
- Never expose the Docker socket over TCP without TLS.

## Key terms

| Term | Meaning |
| --- | --- |
| **entrypoint** | A port Traefik listens on, with a name (`web`, `websecure`). Static. |
| **router** | Matches requests with a `rule` and sends them to a service. Dynamic. |
| **rule** | Expression like `` Host(`a.com`) && PathPrefix(`/api`) ``. Values go in backticks. |
| **service** | Load balancer over one or more servers. Dynamic. |
| **server** | One backend URL inside a service, e.g. `http://172.18.0.4:80`. |
| **middleware** | Request/response processor attached to a router. Dynamic. |
| **provider** | Source of dynamic configuration: Docker, file, Kubernetes... |
| **static config** | How Traefik runs. Read at startup. |
| **dynamic config** | How requests are routed. Updated live. |
| **`@provider` suffix** | Full name of an object, e.g. `auth@file`. Needed when referencing across providers. |
| **`api@internal`** | The built-in service that serves the dashboard and API. |
| **certResolver** | Static config block that gets certificates automatically (Let's Encrypt / ACME). |
