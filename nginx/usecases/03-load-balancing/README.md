# 03 — Load Balancing

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Goal

Spread traffic across three app instances, try three balancing strategies, and watch Nginx route around a dead backend.

## Diagram

```
                     ┌──> app1
curl ──> Nginx ──────┼──> app2
         upstream    └──> app3
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | Nginx + three `whoami` backends |
| `nginx.conf` | Three `upstream` groups and the routes using them |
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

### `upstream`

```nginx
upstream backend {
    server app1:80;
    server app2:80;
    server app3:80;
}
```

A named pool of servers. `proxy_pass http://backend;` sends each request to one of them. `backend` here is the upstream name, not a DNS name.

### `zone`

```nginx
zone backend 64k;
```

Nginx runs several worker processes. Without `zone`, each worker keeps its own round-robin position and its own list of failed servers, so the order you observe looks random and one worker may keep sending traffic to a dead server another worker already gave up on. `zone` puts that state in shared memory. Always add it.

### Balancing methods

| Method | Config | Behavior | Use when |
| --- | --- | --- | --- |
| Round robin | (default) | 1, 2, 3, 1, 2, 3... | Backends are identical, requests are similar cost |
| Weighted | `server app1:80 weight=3;` | app1 gets 3 of every 5 requests | Backends have different capacity |
| Least connections | `least_conn;` | Server with fewest active requests | Request durations vary a lot |
| IP hash | `ip_hash;` | Same client IP, same server | App keeps session state in memory |
| Generic hash | `hash $request_uri consistent;` | Same key, same server | Per-URL caching on backends |

Try them:

```sh
for i in $(seq 10); do curl -s localhost:8080/weighted/ | grep Hostname; done
for i in $(seq 6);  do curl -s localhost:8080/sticky/   | grep Hostname; done
```

`ip_hash` is a crutch. Prefer stateless apps with sessions in Redis or a database: then any backend can serve any request.

### Passive health checks and failover

```nginx
proxy_next_upstream error timeout http_502 http_503;
proxy_connect_timeout 2s;
```

If connecting to a backend fails or times out, Nginx retries the **same request** on the next server. The client never sees the error.

After `max_fails` failures (default `1`) within `fail_timeout` (default `10s`), the server is marked down for `fail_timeout`, then tried again.

```nginx
server app1:80 max_fails=3 fail_timeout=30s;
server app4:80 backup;    # only used when all others are down
```

Open-source Nginx only has these **passive** checks (it notices failures on real traffic). Active checks that poll a health URL are an Nginx Plus feature; HAProxy and Traefik have them for free.

Watch it:

```sh
docker compose stop app2
for i in $(seq 6); do curl -s localhost:8080 | grep Hostname; done   # only app1, app3
docker compose start app2
```

Non-idempotent requests (`POST`, `PATCH`) are **not** retried by default, because the backend may have already processed them. Add `non_idempotent` to `proxy_next_upstream` only if that is safe.

### Upstream keepalive

```nginx
upstream backend { ...; keepalive 16; }

proxy_http_version 1.1;
proxy_set_header Connection "";
```

By default Nginx opens a new TCP connection to the backend for every request. `keepalive` keeps up to 16 idle connections per worker for reuse. The two `proxy_*` lines are required: HTTP/1.0 (the default) and `Connection: close` would end each connection.

### Seeing which backend answered

```nginx
add_header X-Upstream $upstream_addr always;
```

```sh
curl -sI localhost:8080 | grep -i x-upstream
```

```
X-Upstream: 172.18.0.3:80
```

Add `$upstream_addr` to your `log_format` too; it is how you debug "one backend is slow" in production.

## Verify

```sh
./verify.sh
```

## Gotchas

- `stop` a backend vs. `rm` it: if a container is removed, its hostname no longer resolves. Nginx resolved names at startup, so it keeps using the old IP until reload. On a fresh `nginx` start with a missing service you get `host not found in upstream "app2:80"`.
- `ip_hash` behind another proxy or CDN sees one IP for everyone, so all traffic lands on one server. Use `hash $http_x_forwarded_for;` or cookies instead.

## Try next

- Switch `backend` to `least_conn;` and add `server app1:80 max_fails=2 fail_timeout=15s;`.
- Mark `app3` as `backup`, then stop `app1` and `app2`.
- Add `log_format lb '$remote_addr -> $upstream_addr $status $upstream_response_time';` at the top of `nginx.conf` (this file is included inside the `http` context, where `log_format` must live), then `access_log /var/log/nginx/access.log lb;` in the `server` block.

## Clean up

```sh
docker compose down
```
