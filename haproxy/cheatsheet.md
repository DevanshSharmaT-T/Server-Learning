# HAProxy Cheatsheet

## Commands

| Command | What it does |
| --- | --- |
| `haproxy -c -f haproxy.cfg` | Check config, print warnings/errors, exit |
| `haproxy -v` / `haproxy -vv` | Version / version + build options |
| `haproxy -W -f haproxy.cfg` | Start in master-worker mode |
| `haproxy -f haproxy.cfg -p /run/haproxy.pid -sf $(cat /run/haproxy.pid)` | Legacy reload: new process, old ones finish gracefully |
| `systemctl reload haproxy` | Reload via systemd (checks config first in distro units) |
| `docker compose exec haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg` | Check config in this repo |
| `docker compose run --rm haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg` | Check config when the container keeps exiting |
| `docker compose kill -s HUP haproxy` | Graceful reload in Docker |
| `docker compose restart haproxy` | Restart (needed if your editor replaced the mounted file) |
| `docker compose logs -f haproxy` | Follow logs |

## Runtime API

```sh
# Native, Unix socket
echo "show info" | sudo socat stdio /var/lib/haproxy/admin.sock
# Docker (this repo): TCP socket on 127.0.0.1:9999 inside the container
docker compose exec haproxy sh -c 'echo "show info" | nc 127.0.0.1 9999'
```

| Command | What it does |
| --- | --- |
| `help` | List commands |
| `show info` | Process info and counters |
| `show stat` | Stats CSV (field 1 proxy, 2 server, 18 status, 37 last check) |
| `show servers state [<backend>]` | Server addresses, states, weights |
| `disable server <be>/<srv>` / `enable server <be>/<srv>` | Maintenance on / off |
| `set server <be>/<srv> state drain` / `ready` | Drain (no new traffic) / back to normal |
| `set server <be>/<srv> weight <n>` | Change weight |
| `show errors` | Last rejected requests/responses, raw bytes |
| `show table [<name>]` | Stick tables |
| `show sess` | Current sessions |

## Debugging with curl

| Command | Shows |
| --- | --- |
| `curl -I URL` | Response headers only |
| `curl -i URL` | Headers + body |
| `curl -v URL` | Full request/response, TLS handshake |
| `curl -H 'Host: example.com' http://localhost:8080` | Test host-based routing without DNS |
| `curl --resolve example.com:443:127.0.0.1 https://example.com` | Test HTTPS for a domain locally |
| `curl -c jar -b jar URL` | Keep cookies (test stickiness) |
| `curl -w '%{http_code} %{time_total}\n' -o /dev/null -s URL` | Status + total time |
| `curl -s 'http://localhost:8404/stats;csv' \| cut -d, -f1,2,18` | Server states from the stats page |

## Snippets

### Minimal skeleton

```haproxy
global
    log stdout format raw local0

defaults
    mode http
    log global
    option httplog
    timeout connect 5s
    timeout client  30s
    timeout server  30s

frontend web
    bind :8080
    default_backend app

backend app
    server app1 10.0.0.11:8080 check
```

### Reverse proxy with forwarded headers

```haproxy
frontend web
    bind :8080
    option forwardfor
    http-request set-header X-Forwarded-Proto https if { ssl_fc }
    http-request set-header X-Forwarded-Proto http  unless { ssl_fc }
    default_backend app
```

### Load balancing with HTTP health checks

```haproxy
backend app
    balance leastconn
    option httpchk
    http-check send meth GET uri /health ver HTTP/1.1 hdr Host app.example.com
    http-check expect status 200
    default-server check inter 2s fall 3 rise 2 slowstart 10s
    server app1 10.0.0.11:8080 weight 2
    server app2 10.0.0.12:8080
    server app3 10.0.0.13:8080 backup
```

### Retries

```haproxy
defaults
    retries 3
    option redispatch
```

### Cookie stickiness

```haproxy
backend app
    cookie SERVERID insert indirect nocache
    server app1 10.0.0.11:8080 check cookie app1
    server app2 10.0.0.12:8080 check cookie app2
```

### Path and host routing

```haproxy
frontend web
    bind :8080
    acl host_admin hdr(host),field(1,:) -i admin.example.com
    acl path_api   path_beg /api/
    use_backend admin if host_admin       # most specific first
    use_backend api   if path_api
    default_backend web
```

### Strip a path prefix (in the backend, after routing)

```haproxy
backend api
    http-request replace-path ^/api/(.*) /\1
```

### HTTP to HTTPS redirect

```haproxy
http-request redirect scheme https code 301 unless { ssl_fc }
```

### HTTPS

```haproxy
global
    ssl-default-bind-options ssl-min-ver TLSv1.2 no-tls-tickets

frontend web
    bind :80
    bind :443 ssl crt /etc/haproxy/certs/example.com.pem alpn h2,http/1.1
    http-request redirect scheme https code 301 unless { ssl_fc }
    http-response set-header Strict-Transport-Security "max-age=31536000" if { ssl_fc }
    default_backend app
```

`example.com.pem` = certificate + intermediates + private key, concatenated. `crt /etc/haproxy/certs/` (a directory) loads them all and picks by SNI.

### Stats page

```haproxy
frontend stats
    bind :8404
    stats enable
    stats uri /stats
    stats refresh 10s
    stats auth admin:change-me
```

### Health endpoint answered by HAProxy

```haproxy
http-request return status 200 content-type text/plain string "ok" if { path /healthz }
```

### Block a path / restrict by IP

```haproxy
acl from_office src 10.0.0.0/8
http-request deny deny_status 403 if { path_beg /.git /.env }
http-request deny if { path_beg /admin/ } !from_office
```

### Rate limiting (per client IP)

```haproxy
frontend web
    stick-table type ip size 100k expire 30s store http_req_rate(10s)
    http-request track-sc0 src
    http-request deny deny_status 429 if { sc_http_req_rate(0) gt 50 }
```

### Dynamic DNS for servers (Docker, Kubernetes)

```haproxy
resolvers docker
    nameserver dns1 127.0.0.11:53

backend app
    default-server check resolvers docker init-addr last,libc,none
    server app1 app1:80
```

### WebSockets

```haproxy
defaults
    timeout tunnel 1h
```

### TCP mode (database)

```haproxy
listen postgres
    mode tcp
    bind :5432
    option tcplog
    balance leastconn
    server db1 10.0.0.21:5432 check
    server db2 10.0.0.22:5432 check backup
```

## Processing order (HTTP)

1. Frontend `http-request` rules, in file order (all run before routing).
2. Frontend `use_backend` rules: **first match wins**, else `default_backend`.
3. Backend `http-request` rules.
4. `balance` picks a server (skipping DOWN / MAINT servers).
5. Backend `http-response`, then frontend `http-response`.

## Useful sample fetches

| Fetch | Value |
| --- | --- |
| `path` / `url` | Path / path + query string |
| `hdr(host)` | `Host` header (may include port) |
| `hdr(host),field(1,:)` | Host without port |
| `src` | Client IP |
| `method` | HTTP method |
| `req.cook(<name>)` | Cookie value |
| `url_param(<name>)` | Query parameter |
| `ssl_fc` | Client used TLS |
| `ssl_fc_sni` | TLS SNI host name |
| `be_name` / `srv_name` | Backend / server that handled it (response side) |

Use any of them in a string with `%[...]`: `http-request set-header X-Client %[src]`.

## Log termination state (first two characters)

| Code | Meaning |
| --- | --- |
| `--` | Normal |
| `CD` | Client closed connection during data transfer |
| `cD` | Client timeout during data transfer |
| `SC` | Server refused / connect error |
| `sC` | Connect timeout (`timeout connect`) |
| `sH` | Server too slow to send headers (`timeout server`) → `504` |
| `PR` | Blocked by HAProxy (deny rule) |
| `LR` | Answered locally (redirect, `return`) |

## Status codes you will see

| Code | From HAProxy usually means |
| --- | --- |
| `301` / `302` | Your `redirect` rule |
| `400` | Invalid request; `show errors` has the raw bytes |
| `403` | `http-request deny` |
| `408` | Client too slow to send headers (`timeout http-request`) |
| `429` | Your rate-limit `deny_status 429` |
| `502` | Server closed the connection or sent an invalid response |
| `503` | No server available: all DOWN, none matched, or queue timeout |
| `504` | Server too slow (`timeout server`) |
