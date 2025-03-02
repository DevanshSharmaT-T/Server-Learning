# Operations

Commands are shown for Docker Compose (this repo). The dashboard and API examples assume the repo's port layout: `8080` HTTP entrypoint, `8081` dashboard/API.

## Start / stop / reload

| Action | Docker Compose | Native (systemd) |
| --- | --- | --- |
| Start | `docker compose up -d` | `sudo systemctl start traefik` |
| Stop | `docker compose stop traefik` | `sudo systemctl stop traefik` |
| Apply **static** config change | `docker compose up -d --force-recreate traefik` | `sudo systemctl restart traefik` |
| Apply **dynamic** config change (labels) | `docker compose up -d <app>` (recreates the app container) | n/a |
| Apply **dynamic** config change (file provider) | Save the file. Nothing else. | Save the file. Nothing else. |
| Follow logs | `docker compose logs -f traefik` | `journalctl -u traefik -f` |

### Config reload behavior

This is where Traefik differs most from Nginx:

| Change | What happens |
| --- | --- |
| Container started, stopped, or recreated | Docker provider sees the event and rebuilds routes within ~2 s. No action needed. |
| Labels edited in `docker-compose.yml` | Labels are fixed when a container is created. Run `docker compose up -d <service>`: Compose recreates the container, Traefik sees the new labels. Traefik itself is **not** restarted. |
| File provider file edited | Traefik watches the file or directory (`watch: true`, the default) and applies the change live. |
| Static config (flags or `traefik.yml`) edited | Nothing, until Traefik is restarted. There is no "reload static config" signal. |
| New certificate file referenced in file provider | Picked up live, like any dynamic change. |

If a dynamic change is invalid (bad rule, missing middleware), Traefik keeps running. Only the affected router or service is disabled and the error is logged and shown in the dashboard. Everything else keeps working.

Restarting Traefik drops open connections. That is why you keep entrypoints and other static settings stable and push everything else into dynamic config.

## Dashboard and API

### Insecure mode (local learning only)

```
--api.insecure=true
```

This serves the dashboard and REST API on the special `traefik` entrypoint, port `8080` **inside** the container, with no authentication. This repo publishes it on host port `8081`:

- Dashboard: <http://localhost:8081/dashboard/> (the trailing `/` matters)
- API: <http://localhost:8081/api/...>

**Never use insecure mode on a server reachable by others.** The API shows your whole routing table, every backend IP, and the configuration of every middleware.

### API endpoints

| Endpoint | Returns |
| --- | --- |
| `/api/version` | Traefik version |
| `/api/overview` | Counts of routers, services, middlewares, and how many have errors or warnings |
| `/api/entrypoints` | Entrypoints and their addresses |
| `/api/http/routers` | All HTTP routers, with rule, status and errors |
| `/api/http/routers/<name>@<provider>` | One router, e.g. `/api/http/routers/site@docker` |
| `/api/http/services` | All HTTP services, with servers and server health |
| `/api/http/services/<name>@<provider>` | One service, e.g. `/api/http/services/app@docker` |
| `/api/http/middlewares` | All HTTP middlewares |
| `/api/rawdata` | Everything above in one document |

```sh
curl -s localhost:8081/api/http/routers | jq '.[] | {name, rule, status}'
curl -s localhost:8081/api/http/services/app@docker | jq '.serverStatus'
```

The service endpoint is the fastest way to answer "which IP and port is Traefik actually sending traffic to?" (look at `loadBalancer.servers[].url` and `serverStatus`).

### Secure dashboard (production)

Turn off insecure mode and route to the built-in `api@internal` service through a normal router, with authentication and TLS:

```yaml
labels:
  - "traefik.enable=true"
  - "traefik.http.routers.dashboard.rule=Host(`traefik.example.com`) && (PathPrefix(`/api`) || PathPrefix(`/dashboard`))"
  - "traefik.http.routers.dashboard.entrypoints=websecure"
  - "traefik.http.routers.dashboard.tls.certresolver=le"
  - "traefik.http.routers.dashboard.service=api@internal"
  - "traefik.http.routers.dashboard.middlewares=dashboard-auth"
  - "traefik.http.middlewares.dashboard-auth.basicauth.users=admin:$$2y$$10$$..."
```

with static config `--api.dashboard=true` (and **without** `--api.insecure`). These labels go on the Traefik container itself.

## Logs

Traefik writes two different logs.

### Traefik log (`log`)

Traefik's own messages: startup, provider errors, configuration errors, certificate problems.

```
--log.level=INFO
--log.format=common     # or json
```

Levels, most to least verbose: `TRACE`, `DEBUG`, `INFO`, `WARN`, `ERROR`, `FATAL`, `PANIC`. The default is `ERROR`, which hides a lot while learning. This repo uses `INFO`.

`DEBUG` is the level to switch to when a request fails and you do not know why: it logs why containers are skipped and the underlying error for each `502`/`504`. It is noisy; do not leave it on in production.

### Access log (`accessLog`)

One line per request. Off by default.

```
--accesslog=true
--accesslog.format=common     # or json
```

The default `common` format is the Common Log Format plus Traefik fields:

```
172.18.0.1 - - [21/Dec/2026:10:15:32 +0000] "GET /api/users HTTP/1.1" 200 412 "-" "curl/8.5.0" 7 "api@docker" "http://172.18.0.3:80" 1ms
│                │                            │                          │   │   │     │            │  │            │                      └ duration
│                │                            │                          │   │   │     │            │  │            └ backend server used
│                │                            │                          │   │   │     │            │  └ router that matched
│                │                            │                          │   │   │     │            └ request counter
│                │                            │                          │   │   │     └ User-Agent
│                │                            │                          │   │   └ Referer
│                │                            │                          │   └ bytes sent
│                │                            │                          └ status
│                │                            └ request line
│                └ time
└ client IP
```

The router name and backend URL are the two fields Nginx does not give you by default, and they answer most "where did my request go?" questions. A request no router matched shows `404` with no router name.

JSON format is easier to ship to Loki, Elasticsearch and similar tools, and lets you filter fields (`--accesslog.fields.headers.defaultmode=drop` etc.).

### Reading logs

```sh
docker compose logs -f traefik                       # both logs, interleaved (both go to stdout by default)
docker compose logs traefik | grep -E ' (4|5)[0-9]{2} '   # access log lines with 4xx/5xx status
```

Send the access log to its own file with `--accesslog.filepath=/var/log/traefik/access.log` if you want to separate them.

## Health check: `ping`

```
--ping=true
```

Adds `/ping` on the `traefik` entrypoint (the same one as the insecure API). It answers `200 OK` with body `OK` when Traefik is running.

```sh
curl localhost:8081/ping
```

Use it for Docker health checks. The image has a built-in subcommand for that, so you do not need `curl` in the container:

```yaml
traefik:
  healthcheck:
    test: ["CMD", "traefik", "healthcheck", "--ping"]
    interval: 10s
```

Put `ping` on a separate internal entrypoint (`--ping.entrypoint=...`) in production if you do not want it on the API port.

Traefik's `ping` says "Traefik is up". It says nothing about your backends; for those, use service health checks (see [usecase 02](../usecases/02-load-balancing/)).

## Metrics

```
--metrics.prometheus=true
```

Adds `/metrics` on the `traefik` entrypoint in Prometheus format:

```sh
curl -s localhost:8081/metrics | grep '^traefik_'
```

Useful series:

| Metric | Meaning |
| --- | --- |
| `traefik_entrypoint_requests_total` | Requests per entrypoint, method, status code |
| `traefik_service_requests_total` | Requests per service and status code |
| `traefik_service_request_duration_seconds` | Latency histogram per service |
| `traefik_service_server_up` | `1` if a server passes its health check, `0` if not |
| `traefik_config_reloads_total` | How often dynamic config changed |

Router-level series (`traefik_router_*`) are off by default; enable them with `--metrics.prometheus.addrouterslabels=true`.

## Inspecting the running config

```sh
curl -s localhost:8081/api/overview | jq            # any errors or warnings?
curl -s localhost:8081/api/rawdata | jq '.routers'  # every router, with status
docker inspect <container> --format '{{json .Config.Labels}}' | jq   # labels Traefik reads
```

## Upgrading safely

1. Read the migration notes in the [documentation](https://doc.traefik.io/traefik/) for every minor version between yours and the target.
2. Change the image tag in one environment first: `traefik:v3.6` → the new tag. Run `docker compose up -d traefik`.
3. Check `/api/overview` for new errors or warnings and watch the 5xx rate for a few minutes.
4. Roll out everywhere.

Pin exact tags in production (`traefik:v3.6.x`), not `v3` or `latest`, so upgrades only happen when you decide.
