# 02 — Load Balancing

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Goal

Spread traffic across three backend containers that form one Traefik service, add sticky sessions on a second route, and watch Traefik route around a failing backend twice: once through an active health check, once through Docker discovery.

## Diagram

```
                                      service "app" (health check: GET /health every 2s)
                                ┌─────────────────────┐
curl localhost:8080/  ──> router "app" ─────────────┤──> app1:80
                                │                    ├──> app2:80
curl localhost:8080/sticky ──> router "app-sticky" ─┤──> app3:80
                                └─────────────────────┘
                                      service "app-sticky" (cookie lb_sticky)
```

Both services contain the same three containers. They differ only in how they pick one.

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | Traefik + three `whoami` backends sharing one label list |
| `verify.sh` | Checks round robin, sticky cookie, health check failover, Docker discovery |

## Run

```sh
docker compose up -d
for i in 1 2 3 4 5 6; do curl -s localhost:8080 | grep Hostname; done
```

```
Hostname: app1
Hostname: app2
Hostname: app3
Hostname: app1
Hostname: app2
Hostname: app3
```

The exact order may differ; each backend gets every third request.

## Walkthrough

### One service, several containers

```yaml
x-app-labels: &app-labels
  - "traefik.enable=true"
  - "traefik.http.routers.app.rule=Host(`localhost`)"
  - "traefik.http.services.app.loadbalancer.server.port=80"
  ...

app1:
  labels: *app-labels
app2:
  labels: *app-labels
```

Each container says "I belong to service `app`". Traefik merges identical definitions: the service ends up with one **server** per container.

```sh
curl -s localhost:8081/api/http/services/app@docker | jq '.loadBalancer.servers'
```

```json
[
  { "url": "http://172.18.0.3:80" },
  { "url": "http://172.18.0.4:80" },
  { "url": "http://172.18.0.5:80" }
]
```

The settings must be **identical** on every container. If `app1` had `healthcheck.interval=2s` and `app2` had `5s`, Traefik would log a conflict and not create the service at all. The YAML anchor (`&app-labels` / `*app-labels`) guarantees they match. `x-` keys at the top level of a Compose file are ignored by Compose, which makes them a handy place for anchors.

Replicas work the same way: `docker compose up -d --scale app1=3` would give three containers with the same labels and therefore three more servers. This usecase uses named services instead, so that each backend has its own `hostname` and can be targeted in the demo.

### Balancing method

Traefik's default is **weighted round robin** with equal weights: 1, 2, 3, 1, 2, 3. There is no `least_conn` option. Recent v3 releases add a `strategy` option whose `p2c` value (power of two choices) picks the less busy of two random servers:

```yaml
- "traefik.http.services.app.loadbalancer.strategy=p2c"
```

Weights per server, weighted services (canary releases: 90% to v1, 10% to v2) and mirroring are configured with the [file provider](../../docs/03-config-anatomy.md#file-provider), not with Docker labels.

### Sticky sessions

```yaml
- "traefik.http.services.app-sticky.loadbalancer.sticky.cookie=true"
- "traefik.http.services.app-sticky.loadbalancer.sticky.cookie.name=lb_sticky"
- "traefik.http.services.app-sticky.loadbalancer.sticky.cookie.httponly=true"
```

On the first response Traefik sets a cookie identifying the chosen server:

```sh
curl -si localhost:8080/sticky | grep -i set-cookie
```

```
Set-Cookie: lb_sticky=8f9b...; Path=/; HttpOnly
```

Clients that send it back always reach the same server (as long as it is healthy):

```sh
curl -s -c jar.txt localhost:8080/sticky > /dev/null
for i in 1 2 3 4 5; do curl -s -b jar.txt localhost:8080/sticky | grep Hostname; done
rm jar.txt
```

This is cookie-based, not IP-based like Nginx's `ip_hash`, so it keeps working when many users share one IP (offices, mobile carriers, a CDN in front). The cookie value is a hash, not the backend IP, so it does not leak your internal addresses.

As with any sticky setup, prefer stateless apps (sessions in Redis or a database) so that stickiness is an optimisation, not a requirement.

### Routing two services from the same containers

A container can define several routers and several services. Then every router must say which service it uses (`routers.app.service=app`, `routers.app-sticky.service=app-sticky`); Traefik will not guess.

Both rules match `localhost/sticky`. `app-sticky` wins because its rule string is longer and default priority is the rule length (see [priority](../../docs/03-config-anatomy.md#priority)).

### Active health checks

```yaml
- "traefik.http.services.app.loadbalancer.healthcheck.path=/health"
- "traefik.http.services.app.loadbalancer.healthcheck.interval=2s"
- "traefik.http.services.app.loadbalancer.healthcheck.timeout=1s"
```

Traefik itself sends `GET /health` to every server every 2 seconds. If a server answers with a status outside 2xx/3xx, or not within 1 second, it is removed from rotation. When it answers correctly again, it is added back. Clients never notice.

This is the feature open-source Nginx does not have (it only has passive checks on real traffic). Here it is free.

`whoami` has a convenient `/health` endpoint: `POST` a status code to it and it returns that code from then on. Make `app2` "sick" while its container keeps running:

```sh
docker compose exec traefik wget -qO- --post-data=500 http://app2/health
for i in $(seq 6); do curl -s localhost:8080 | grep Hostname; done     # only app1, app3
curl -s localhost:8081/api/http/services/app@docker | jq '.serverStatus'
```

```json
{
  "http://172.18.0.3:80": "UP",
  "http://172.18.0.4:80": "DOWN",
  "http://172.18.0.5:80": "UP"
}
```

Heal it:

```sh
docker compose exec traefik wget -qO- --post-data=200 http://app2/health
```

The request is sent from inside the Traefik container because the backends are not published on the host, and the `whoami` image has no shell or tools.

Only the `app` service has a health check. Health checks are per service, so `app-sticky` would keep sending its stuck clients to a sick `app2`. In production give every service its own health check.

Other useful options: `healthcheck.port` (check a different port than traffic), `healthcheck.hostname`, `healthcheck.headers.<name>`, `healthcheck.scheme`.

### Docker discovery: the other failover

```sh
docker compose stop app3
for i in $(seq 6); do curl -s localhost:8080 | grep Hostname; done     # only app1, app2
docker compose start app3
```

This is a different mechanism. The Docker provider only considers running containers. When one stops, the provider sees the Docker event, and Traefik removes the server from the configuration altogether (it is gone from `/api/http/services/app@docker`, not marked `DOWN`). Starting it adds it back. No health check is involved.

| Situation | Detected by |
| --- | --- |
| Container stopped, crashed, removed | Docker provider (events) |
| Container running but app broken, hung or overloaded | Health check |

You want both.

## Verify

```sh
./verify.sh
```

It takes about 25 seconds: it waits for health checks and Docker events to take effect.

## Gotchas

- There are a few seconds between a backend failing and Traefik noticing (health check interval, or the ~2 s provider throttle). Requests that hit the failing server in that window still fail; Traefik does not retry them unless you add the `retry` middleware (`traefik.http.middlewares.<name>.retry.attempts=2`), and retrying non-idempotent requests (`POST`) can run them twice.
- If **all** servers fail the health check, the service has no servers left and Traefik answers `503 Service Unavailable`.
- The health check path must be cheap and must not require authentication. A health check that hits the database on every call can take the database down at scale.
- A container with a Docker `healthcheck:` is ignored by Traefik until Docker reports it healthy. That is a separate mechanism from Traefik's health check, and both can be used together.

## Try next

- Switch the strategy to `p2c` and run 30 requests: how evenly is traffic spread?
- Mark both `app1` and `app2` unhealthy. Then mark `app3` unhealthy too, and look at the status code.
- Add `traefik.http.services.app-sticky.loadbalancer.sticky.cookie.secure=true`. Why does the cookie stop working over plain HTTP in a browser?
- Scale with replicas: replace the three services with one `app` service and `deploy: { replicas: 3 }`, then use the IP lines in the `whoami` output to see the balancing.

## Clean up

```sh
docker compose down
```
