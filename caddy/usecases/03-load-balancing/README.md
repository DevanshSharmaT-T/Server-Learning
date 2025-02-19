# 03 — Load Balancing

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Goal

Spread traffic across three app instances, try three balancing policies, and watch Caddy's active and passive health checks route around a dead backend.

## Diagram

```
                           ┌──> app1   ◄─┐
curl ──> Caddy ────────────┼──> app2   ◄─┼── GET /health every 2s
         reverse_proxy     └──> app3   ◄─┘   (active health check)
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | Caddy + three `whoami` backends |
| `Caddyfile` | Three `reverse_proxy` setups with different policies |
| `verify.sh` | Checks balancing and failover (stops and restarts `app2`) |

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

## Walkthrough

### Several upstreams = load balancing

```caddy
reverse_proxy app1:80 app2:80 app3:80
```

There is no separate `upstream` block like in Nginx. List more than one backend and Caddy balances between them. The pool, its health, and the policy all belong to this one `reverse_proxy`.

Caddy is a single process, so there is no per-worker state to share and no equivalent of Nginx's `zone`. Round robin really is 1, 2, 3, 1, 2, 3.

### Policies: `lb_policy`

| Policy | Config | Behavior | Use when |
| --- | --- | --- | --- |
| Random | (default) | Random backend | Good default for many clients |
| Round robin | `lb_policy round_robin` | 1, 2, 3, 1, 2, 3... | Backends are identical, requests are similar cost |
| Weighted round robin | `lb_policy weighted_round_robin 3 1 1` | app1 gets 3 of every 5 requests | Backends have different capacity |
| Least connections | `lb_policy least_conn` | Backend with fewest active requests | Request durations vary a lot |
| IP hash | `lb_policy ip_hash` | Same client IP, same backend | App keeps session state in memory |
| Cookie | `lb_policy cookie` | Sets a cookie, sticks to one backend | Sticky sessions behind NAT or a CDN |
| First | `lb_policy first` | First available backend in the list | Primary/backup setups |

Note the default: **random**, not round robin. That is why the main route sets `lb_policy round_robin` explicitly.

Try them:

```sh
for i in $(seq 10); do curl -s localhost:8080/weighted/ | grep Hostname; done
for i in $(seq 6);  do curl -s localhost:8080/sticky/   | grep Hostname; done
```

`weighted_round_robin` needs one weight per upstream, in the same order. `ip_hash` is a crutch: prefer stateless apps with sessions in Redis or a database. `lb_policy first` with `app1 app2` gives you "app2 is the backup".

### Retries

```caddy
lb_try_duration 5s
lb_try_interval 250ms
```

When a backend cannot be reached, Caddy can pick **another** backend and try the same request again. `lb_try_duration` is the total time it keeps trying. It defaults to `0`, which means **no retries**: one failed connection is one `502` for the client. Turning it on is almost always what you want with more than one upstream.

If Caddy could not connect at all, any request may be retried: the backend never saw it. If the connection worked but the exchange then failed, only `GET` requests are retried by default, because a `POST` may already have been processed. This is the same reasoning as Nginx not retrying `POST` by default. The `lb_retry_match` subdirective changes which requests qualify.

### Active health checks

```caddy
health_uri /health
health_interval 2s
health_timeout 1s
health_status 2xx
```

Caddy sends `GET /health` to each backend every 2 seconds, in the background, whether or not there is traffic. A backend that answers with anything other than a 2xx, or not within 1 second, is marked unhealthy and receives no traffic until a later check passes. `whoami` has a built-in `/health` endpoint that answers `200`.

In Nginx this is a paid Nginx Plus feature. In Caddy it is standard.

### Passive health checks

```caddy
fail_duration 30s
max_fails 1
unhealthy_status 5xx
```

Passive checks watch real requests. If a request to a backend fails (cannot connect, or a 5xx response because of `unhealthy_status`), that counts as a failure for `fail_duration`. With `max_fails 1`, a single failure takes the backend out for 30 seconds.

`fail_duration` is what enables passive checks; without it, failures are not remembered.

A backend is used only if **both** kinds of check consider it healthy. After `app2` comes back, active checks see it healthy within 2 seconds, but if a real request failed against it, passive checks keep it out until the 30 seconds are over.

Watch it:

```sh
docker compose stop app2
for i in $(seq 6); do curl -s localhost:8080 | grep Hostname; done   # only app1, app3
docker compose start app2
```

### Seeing which backend answered

```caddy
header_down X-Upstream {http.reverse_proxy.upstream.hostport}
```

`header_down` sets a header on the response going back to the client. The placeholder is the backend that served this request.

```sh
curl -sI localhost:8080 | grep -i x-upstream
```

```
X-Upstream: app1:80
```

The admin API shows the pool from Caddy's side, including failure counts:

```sh
docker compose exec caddy wget -qO- http://localhost:2019/reverse_proxy/upstreams
```

## Verify

```sh
./verify.sh
```

## Gotchas

- Each `reverse_proxy` has its own policy and health check settings. Here only the main route has health checks; `/weighted/` and `/sticky/` would still send traffic to a dead `app2`.
- A `health_uri` that the app does not serve (typo, or an app that returns 404 there) marks **every** backend unhealthy. Clients then get `503` with `no upstreams available` in the logs, even though the app is fine.
- `ip_hash` behind another proxy or CDN sees one IP for everyone, so all traffic lands on one backend. Use `client_ip_hash` with `trusted_proxies`, or `lb_policy cookie`.
- Health checks hit `/health` on each backend every 2 seconds, forever. On a real app with many instances, choose an interval that does not flood its logs.

## Try next

- Make a backend unhealthy without stopping it. `whoami` lets you change the status its `/health` returns with a `POST`:
  ```sh
  docker compose exec caddy wget -qO- --post-data=500 http://app3:80/health
  for i in $(seq 6); do curl -s localhost:8080 | grep Hostname; done     # no app3 after ~2s
  docker compose exec caddy wget -qO- --post-data=200 http://app3:80/health
  ```
- Switch the main route to `lb_policy least_conn` and remove `lb_try_duration`. Stop `app2` and count how many requests fail before the health check catches up.
- Set `lb_policy first` and stop `app1`: everything moves to `app2`.

## Clean up

```sh
docker compose down -v
```
