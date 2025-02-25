# 02 — Load Balancing and Health Checks

**Level:** 🟡 Intermediate · **Time:** ~25 min

## Goal

Spread traffic across three app instances with four balancing strategies, let HAProxy **actively** health-check every server, and watch it remove a dead server and add it back on its own.

## Diagram

```
                                ┌──> app1   ✔ GET /health 200
curl ──> HAProxy :8080 ─────────┼──> app2   ✔ GET /health 200
         frontend web           └──> app3   ✔ GET /health 200
           ├─ /weighted/ → backend weighted     ▲
           ├─ /least/    → backend least        │ every 2s
           ├─ /sticky/   → backend sticky       │
           └─ anything   → backend app     health checker
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | HAProxy + three `whoami` backends |
| `haproxy.cfg` | Four backends with different balancing, health checks, DNS resolvers |
| `verify.sh` | Checks balancing and failover (stops and restarts `app2`, takes about a minute) |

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

### Backends and `balance`

```haproxy
backend app
    balance roundrobin
    server app1 app1:80
    server app2 app2:80
    server app3 app3:80
```

A backend is a named pool of servers. `balance` picks the algorithm.

| Method | Config | Behavior | Use when |
| --- | --- | --- | --- |
| Round robin | `balance roundrobin` (default) | 1, 2, 3, 1, 2, 3... | Backends are identical, requests are similar cost |
| Weighted | `server app1 app1:80 weight 3` | app1 gets 3 of every 5 requests | Backends have different capacity |
| Least connections | `balance leastconn` | Server with the fewest active connections | Request durations vary a lot, WebSockets, databases |
| Source hash | `balance source` | Same client IP, same server | Stickiness without cookies |
| Cookie | `cookie SERVERID insert ...` | Same browser, same server | App keeps session state in memory |

Try them:

```sh
for i in $(seq 10); do curl -s localhost:8080/weighted/ | grep Hostname; done
for i in $(seq 6);  do curl -s localhost:8080/least/    | grep Hostname; done
```

With quick, identical requests, `leastconn` looks like round robin: every server has 0 active connections, so HAProxy rotates among them. The difference shows when some requests are slow.

Unlike Nginx, HAProxy runs **one process** with threads that share the balancing state, so round robin order is exact without any extra setting (Nginx needs `zone` for that).

### Cookie stickiness

```haproxy
backend sticky
    cookie SERVERID insert indirect nocache
    server app1 app1:80 cookie app1
```

The first response gets `Set-Cookie: SERVERID=app1`. The browser sends it back, and HAProxy routes that request to `app1`. `indirect` strips the cookie before the request reaches the app, so the app never sees it.

```sh
curl -s -c jar.txt -b jar.txt localhost:8080/sticky/ | grep Hostname   # repeat: always the same
curl -sI localhost:8080/sticky/ | grep -i set-cookie
rm jar.txt
```

If the chosen server goes DOWN, HAProxy sends the user to another server and resets the cookie. Stickiness is a crutch: prefer stateless apps with sessions in Redis or a database, so any server can serve any request.

### Active health checks

```haproxy
option httpchk GET /health
http-check expect status 200
default-server check inter 2s fall 2 rise 2 ...
```

- `check` on a server turns health checks on. With nothing else, a check is a TCP connect.
- `option httpchk GET /health` makes it a real HTTP request. A server that accepts connections but returns errors is now caught too. `whoami` answers `/health` with `200`.
- `http-check expect status 200` only accepts `200` (by default any 2xx or 3xx passes).
- `inter 2s fall 2 rise 2`: check every 2 seconds, mark DOWN after 2 failures, UP after 2 successes.
- `default-server` applies these options to every `server` line below it in the backend.

This is the big difference from open-source Nginx, which only has passive checks (it notices a dead server when a real user request fails). HAProxy finds out before users do.

Watch it:

```sh
docker compose logs -f haproxy &          # follow logs in the background
docker compose stop app2
```

Within a few seconds:

```
[WARNING]  (8) : Server app/app2 is DOWN, reason: Layer4 timeout, check duration: 2001ms. 2 active and 0 backup servers left. 0 sessions active, 0 requeued, 0 remaining in queue.
```

```sh
for i in $(seq 6); do curl -s localhost:8080 | grep Hostname; done   # only app1, app3
docker compose start app2                                            # comes back after 2 passing checks
kill %1                                                              # stop following logs
```

The reason may also read `Layer4 connection problem`, depending on how the network reports the stopped container. Both mean "could not open a TCP connection".

### Retries and redispatch

```haproxy
timeout connect 2s
retries 3
option redispatch
```

Between a server dying and the health check noticing it, real requests can still be sent to it. If the TCP connection fails, HAProxy retries up to 3 times, and with `redispatch` the last retry goes to a **different** server. The client sees a short delay, not an error.

The default retries are about **connection** problems. The `retry-on` directive controls exactly which failures trigger a retry; read its documentation before widening it, because resending a `POST` the app already processed can duplicate an order or a payment.

### Docker DNS and `resolvers`

```haproxy
resolvers docker
    nameserver dns1 127.0.0.11:53
    hold valid 10s

default-server ... resolvers docker init-addr libc,none
```

Without a `resolvers` section, HAProxy resolves `app2` **once, at startup**. When the `app2` container is stopped and started again, Docker may give it a new IP, and HAProxy would keep checking the old one forever (until a restart).

`127.0.0.11` is the DNS server Docker provides inside every container on a user-defined network (Compose creates one). With `resolvers docker`, HAProxy keeps asking it and follows IP changes. `init-addr libc,none` means: at startup, try the normal resolver; if the name does not resolve yet, start anyway with the server in maintenance instead of refusing to start.

## Verify

```sh
./verify.sh
```

It takes about a minute: it stops `app2`, waits for health checks, tests failover, then starts `app2` and waits for it to rejoin.

## Gotchas

- A health check that is **too cheap** (`/health` returns 200 even when the database is down) keeps broken servers in rotation. A check that is **too expensive** (runs a full query) can overload servers when you have many HAProxy instances. Aim for "can this instance serve a request".
- Health checks go to the same port as traffic unless you add `port <n>` to the server. A wrong check port marks everything DOWN. See [Lab 02](../../labs/02-all-servers-down/).
- `option httpchk GET /health` sends an HTTP/1.0 request with no `Host` header. Apps behind virtual hosts may answer `400` or `404`. Use `http-check send meth GET uri /health ver HTTP/1.1 hdr Host example.com`.
- `balance source` behind a CDN or another proxy sees one IP for everyone, so all traffic lands on one server.

## Try next

- Make one server unhealthy without stopping it. `whoami` lets you set the status code of `/health` with a POST. Send it through HAProxy (it lands on whichever server is next in rotation) and watch the logs for which one goes DOWN:
  ```sh
  curl -X POST -d 500 localhost:8080/health
  ```
  Restore it by restarting that container.
- Mark `app3` as `backup` (`server app3 app3:80 backup`), then stop `app1` and `app2`.
- Add `slowstart 20s` to `default-server`, stop and start `app2`, and see its traffic share ramp up.

## Clean up

```sh
docker compose down
```
