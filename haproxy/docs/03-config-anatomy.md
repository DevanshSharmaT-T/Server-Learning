# Config Anatomy

## A minimal complete config

This is a full `haproxy.cfg`. Every usecase in this repo is a variation of it.

```haproxy
global
    # Process-wide settings.
    log stdout format raw local0       # send logs to stdout (Docker reads them)
    maxconn 4096                       # total concurrent connections for the process

defaults
    # Applied to every frontend/backend defined after this section.
    mode http                          # parse HTTP (Layer 7)
    log global                         # use the log target from `global`
    option httplog                     # detailed HTTP log line
    timeout connect 5s                 # max time to open a TCP connection to a server
    timeout client  30s                # max client inactivity
    timeout server  30s                # max server inactivity

frontend web
    # Where clients connect.
    bind :8080
    acl is_api path_beg /api/
    use_backend api if is_api
    default_backend app

backend app
    # Pool of servers for everything else.
    balance roundrobin
    server app1 app1:80 check
    server app2 app2:80 check

backend api
    server api1 api:80 check
```

## Sections

```
global                 ← process: logging, limits, TLS defaults, Runtime API socket
defaults               ← default settings for the proxies below it
frontend <name>        ← listens (bind), applies rules, picks a backend
backend <name>         ← balances across servers, health-checks them
listen <name>          ← frontend + backend in one (stats page, simple TCP)
resolvers <name>       ← DNS servers for re-resolving server names at runtime
```

Rules of the format:

- A section starts with its keyword and ends where the next section starts. **No braces, no semicolons.**
- Indentation is only for humans. It is conventional to indent everything inside a section.
- One setting per line. Comments start with `#`.
- Names (`frontend web`, `backend app`) are yours to choose. `use_backend` and `default_backend` refer to backends by name.
- Arguments with spaces need quotes: `http-response set-header X-Note "hello world"`.
- Time values default to **milliseconds**. `timeout connect 5000` is 5 seconds. Always write a unit (`5s`, `30s`, `1m`) to avoid surprises.
- `defaults` applies to every proxy **below** it in the file. You can have several `defaults` sections; each one replaces the previous for what follows.

## `global`

| Setting | Purpose | Example |
| --- | --- | --- |
| `log` | Where log lines go | `log stdout format raw local0` |
| `maxconn` | Max concurrent connections for the whole process | `maxconn 4096` |
| `stats socket` | Enable the Runtime API | `stats socket /var/lib/haproxy/admin.sock mode 660 level admin` |
| `nbthread` | Number of threads (default: one per CPU available) | `nbthread 4` |
| `ssl-default-bind-options` | TLS settings for every `bind ... ssl` | `ssl-default-bind-options ssl-min-ver TLSv1.2` |
| `user` / `group` / `chroot` | Drop privileges (native installs started as root) | `chroot /var/lib/haproxy` |

## `defaults`

Holds anything you would otherwise repeat in every proxy: `mode`, `log`, `option`s, `timeout`s, `retries`, even `default-server`.

### Timeouts

HAProxy warns at startup if `connect`, `client` or `server` timeouts are missing. Without them, a stuck connection can stay open forever.

| Timeout | Applies to | Meaning |
| --- | --- | --- |
| `timeout connect` | backend | Max time to establish the TCP connection to a server. Keep it short (`2s` to `5s`). |
| `timeout client` | frontend | Max time the client may stay silent (while HAProxy waits for data from it). |
| `timeout server` | backend | Max time the server may stay silent, including the time it takes to produce a response. Exceeded before headers arrive: client gets `504`. |
| `timeout http-request` | frontend | Max time to receive the complete request headers. Protects against slow-header attacks. Exceeded: `408`. |
| `timeout http-keep-alive` | frontend | Max idle time between two requests on a kept-alive client connection. |
| `timeout queue` | backend | Max time a request may wait in the queue when all servers are at `maxconn`. Exceeded: `503`. |
| `timeout check` | backend | Read timeout for health check responses (connect uses `timeout connect`). |
| `timeout tunnel` | both | Inactivity timeout once a connection becomes a tunnel (WebSocket, `CONNECT`). Replaces `client`/`server` for those. |

## `frontend`

### `bind`

```haproxy
bind :8080                                   # all IPv4 addresses, port 8080
bind 127.0.0.1:8080                          # localhost only
bind [::]:8080 v4v6                          # IPv6 and IPv4
bind :8443 ssl crt /etc/haproxy/certs/site.pem alpn h2,http/1.1   # TLS, HTTP/2
```

A frontend can have several `bind` lines. In Docker with the official image, use ports above 1024 (see [install](01-install.md#things-that-are-different-about-the-official-image)).

### `mode`

`mode http` or `mode tcp`. Usually set in `defaults`. A frontend in `mode http` can only use backends in `mode http`.

### ACLs

An ACL is a named condition:

```haproxy
acl <name> <sample fetch>[,<converter>...] [flags] <pattern> [<pattern>...]
```

```haproxy
acl is_api       path_beg /api/                    # path starts with /api/
acl is_static    path_end .css .js .png            # any of these patterns
acl host_admin   hdr(host),field(1,:) -i admin.example.com   # Host header without port, case-insensitive
acl from_office  src 10.0.0.0/8 192.168.1.0/24     # client IP in a range
acl is_post      method POST
acl is_https     ssl_fc                            # connection arrived over TLS
```

| Sample fetch | Value |
| --- | --- |
| `path` | Path without query string: `/api/users` |
| `url` | Path with query string |
| `hdr(<name>)` | A request header, e.g. `hdr(host)` |
| `src` | Client IP address |
| `method` | `GET`, `POST`... |
| `req.cook(<name>)` | A cookie value |
| `url_param(<name>)` | A query string parameter |
| `ssl_fc` | True if the client connection uses TLS |

`path_beg`, `path_end`, `path_reg`, `hdr_beg(host)`... are shortcuts for "fetch + match method". The long form is `path -m beg /api/`.

| Flag | Meaning |
| --- | --- |
| `-i` | Case-insensitive match |
| `-m <method>` | Match method: `str`, `beg`, `end`, `sub`, `reg`, `dom`, `found` |
| `-f <file>` | Load patterns from a file, one per line |

Using ACLs in conditions:

```haproxy
use_backend api if is_api                    # one ACL
use_backend api if is_api is_post            # AND: both must be true (space = AND)
use_backend api if is_api || is_static       # OR
use_backend web if !is_api                   # NOT
use_backend api if { path_beg /api/ }        # anonymous inline ACL, spaces inside { } required
```

Declaring two ACLs with the **same name** ORs them:

```haproxy
acl is_api path /api
acl is_api path_beg /api/        # is_api = "/api" exactly OR anything under "/api/"
```

Some ACLs are predefined: `TRUE`, `FALSE`, `LOCALHOST`, `METH_GET`, `METH_POST`, `HTTP_1.1`, and more.

### `use_backend` and `default_backend`

```haproxy
use_backend admin if host_admin      # checked first
use_backend api   if is_api          # checked second
default_backend   web                # if nothing above matched
```

**`use_backend` rules are evaluated in the order they are written, and the first one that matches wins.** Put the most specific rule first. If no rule matches and there is no `default_backend`, the client gets `503`. Practice: [Lab 03](../labs/03-acl-order/).

### `http-request` rules

Act on the request before it is forwarded. Evaluated top to bottom; some actions (`deny`, `redirect`, `return`) stop processing.

```haproxy
http-request deny deny_status 403 if { path_beg /internal/ }
http-request redirect scheme https code 301 unless { ssl_fc }
http-request return status 200 content-type text/plain string "ok" if { path /healthz }
http-request set-header X-Forwarded-Proto https if { ssl_fc }
http-request del-header X-Debug
http-request replace-path ^/api/(.*) /\1        # strip /api prefix
http-request set-var(txn.host) hdr(host)
```

`http-response` rules work the same way on the response:

```haproxy
http-response set-header Strict-Transport-Security "max-age=31536000"
http-response del-header Server
```

### Order of processing

This is the most misunderstood part of HAProxy.

```
request in
  │
  ├─ frontend: tcp-request rules
  ├─ frontend: http-request rules      (all of them, in file order)
  ├─ frontend: use_backend rules       (first match wins) → default_backend
  ├─ backend:  http-request rules
  ├─ backend:  balance → pick a server
  │
response back
  ├─ backend:  http-response rules
  └─ frontend: http-response rules
```

Consequences:

- All `http-request` rules in a frontend run **before** any `use_backend`, even if you wrote them below it. HAProxy warns when rules are written out of order.
- ACLs are evaluated when they are **used**, not where they are declared. If an `http-request` rule in the frontend rewrites the path, a later `use_backend if { path_beg /api/ }` sees the **rewritten** path. Rewrite in the backend instead, after routing is decided.

## `backend`

```haproxy
backend app
    balance roundrobin
    option httpchk GET /health
    http-check expect status 200
    default-server check inter 2s fall 3 rise 2
    server app1 10.0.0.11:8080
    server app2 10.0.0.12:8080 weight 2
    server app3 10.0.0.13:8080 backup
```

### `balance`

| Algorithm | Behavior | Use when |
| --- | --- | --- |
| `roundrobin` (default) | 1, 2, 3, 1, 2, 3, respecting weights | Similar servers, similar requests |
| `static-rr` | Like roundrobin, weights cannot change at runtime | Very large server lists |
| `leastconn` | Server with the fewest active connections | Long or uneven requests, WebSockets, databases |
| `first` | Fill the first server up to `maxconn`, then the next | Scale-to-zero setups |
| `source` | Hash of client IP | Stickiness without cookies (breaks behind a CDN) |
| `uri` | Hash of the path | Cache servers: same URL, same cache |
| `hdr(<name>)` | Hash of a header | Per-tenant stickiness |
| `random` | Random choice (power of two choices) | Many HAProxy instances balancing the same servers |

### `server` line options

```haproxy
server <name> <address>:<port> [options...]
```

| Option | Purpose |
| --- | --- |
| `check` | Enable active health checks for this server |
| `inter 2s` | Time between checks |
| `fall 3` / `rise 2` | Failed / passed checks in a row to go DOWN / UP |
| `port 8081` | Send health checks to a different port than traffic |
| `addr 10.0.0.9` | Send health checks to a different address |
| `weight 50` | Relative share of traffic (default 1, max 256) |
| `backup` | Only used when every non-backup server is DOWN |
| `maxconn 100` | Max concurrent connections to this server; extra requests wait in a queue |
| `disabled` | Start in maintenance mode (no traffic, enable at runtime) |
| `cookie <value>` | Value written into the stickiness cookie for this server |
| `slowstart 30s` | Ramp traffic up gradually after the server comes back UP |
| `ssl verify none` / `ssl verify required ca-file <file>` | Use TLS to the server |
| `resolvers <name>` | Re-resolve the host name at runtime using that `resolvers` section |
| `init-addr last,libc,none` | How to resolve at startup; `none` lets HAProxy start even if the name does not resolve yet |
| `send-proxy` | Prepend the PROXY protocol header (server must expect it) |

`default-server` sets options for every `server` line that follows in the section (or for every backend, if put in `defaults`):

```haproxy
default-server check inter 2s fall 3 rise 2
```

### Health check options

```haproxy
option httpchk GET /health                        # send this request instead of a bare TCP connect
http-check expect status 200                      # only 200 counts as healthy (default: 2xx and 3xx)
```

Newer syntax (2.2+), which also lets you send a `Host` header, which many apps require:

```haproxy
option httpchk
http-check send meth GET uri /health ver HTTP/1.1 hdr Host app.example.com
http-check expect status 200
```

## `resolvers` (dynamic DNS)

HAProxy resolves server host names **once, at startup**, through the system resolver. If a container is recreated with a new IP, HAProxy keeps using the old one until reload, and if a name does not resolve at startup HAProxy refuses to start.

A `resolvers` section makes HAProxy re-resolve names while running:

```haproxy
resolvers docker
    nameserver dns1 127.0.0.11:53      # Docker's embedded DNS server
    hold valid 10s                     # how long to trust a good answer

backend app
    default-server check resolvers docker init-addr libc,none
    server app1 app1:80
```

`parse-resolv-conf` inside a `resolvers` section reads the name servers from `/etc/resolv.conf` instead of listing them. See [usecase 02](../usecases/02-load-balancing-health-checks/).

## `listen`

A shortcut for a frontend and backend with the same name:

```haproxy
listen postgres
    mode tcp
    bind :5432
    balance leastconn
    option pgsql-check user haproxy
    server db1 10.0.0.21:5432 check
    server db2 10.0.0.22:5432 check backup
```

## Validate config

Always check before reloading:

```sh
haproxy -c -f /etc/haproxy/haproxy.cfg                                          # native
docker compose exec haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg    # in this repo
```

```
Configuration file is valid
```

Warnings (`[WARNING]`) do not fail the check, but read them: missing timeouts and rules in the wrong order are reported as warnings. Errors are reported as `[ALERT]` with the file name and line number.
