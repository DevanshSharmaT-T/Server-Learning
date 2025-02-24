# Troubleshooting

First steps, always:

```sh
docker compose exec haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg   # is the config valid?
docker compose logs haproxy                                                     # alerts, warnings, request logs
curl -v http://localhost:8080                                                   # what exactly comes back?
curl -s 'http://localhost:8404/stats;csv' | cut -d, -f1,2,18                    # server states, if a stats page is enabled
```

HAProxy prefixes its own messages with a level: `[NOTICE]`, `[WARNING]` or `[ALERT]`. Alerts are errors. The exact prefix (process ID, `config :`) varies a little between versions; the text after it is what to read.

---

## Container exits right after start / `Fatal errors found in configuration.`

**Cause:** The config has an error. HAProxy prints one `[ALERT]` per problem, with the file and line number, then refuses to start.

Two families of errors:

- **Parse errors**, reported with `parsing [<file>:<line>]`. A misspelled keyword (the message says `unknown keyword` and names the section it was found in), a bad value such as `unknown proxy mode 'htpp'.`, or a missing argument. Recent versions often add a "did you mean" suggestion.
- **Reference errors**, found after the whole file parsed, so they appear only once parse errors are fixed. For example `unable to find required default_backend: 'app'.` when no backend has that exact name.

**Fix:** Run the check, fix the first alert, run it again.

```sh
docker compose run --rm haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg
```

`run --rm` works even when the container keeps crashing; `exec` needs a running container.

Practice: [Lab 01](../labs/01-config-wont-load/).

---

## `could not resolve address 'app1'`

**Cause:** At startup HAProxy resolves every `server` host name. This one does not resolve: a typo, the service is not in the same Compose file or network, or its container does not exist yet.

**Fix:** Make the name match the Compose service name. If you want HAProxy to start anyway and pick the server up when it appears, tell it not to fail at startup and to keep resolving:

```haproxy
resolvers docker
    nameserver dns1 127.0.0.11:53

backend app
    default-server init-addr last,libc,none resolvers docker
    server app1 app1:80 check
```

---

## `cannot bind socket` ... `Permission denied` / `Address already in use`

**Cause:** HAProxy could not open a `bind` port.

- `Permission denied`: the official image runs as the non-root `haproxy` user. Ports below 1024 may be refused, depending on the container runtime.
- `Address already in use`: another process already holds the port.

**Fix:** Bind a high port inside the container (`bind :8080`) and map it in Compose (`"80:8080"`), or start the container with `--sysctl net.ipv4.ip_unprivileged_port_start=0`. For "in use", find the other process:

```sh
sudo ss -ltnp | grep ':8080 '
```

---

## `[WARNING]` ... `missing timeouts for frontend 'web'`

**Cause:** `timeout client`, `timeout connect` or `timeout server` is not set. It is only a warning, so HAProxy starts, but connections that stall are never closed and pile up until you run out of resources.

**Fix:** Set all three in `defaults`:

```haproxy
defaults
    timeout connect 5s
    timeout client  30s
    timeout server  30s
```

---

## `503 Service Unavailable` — "No server is available to handle this request."

The client receives HAProxy's built-in page:

```html
<html><body><h1>503 Service Unavailable</h1>
No server is available to handle this request.
</body></html>
```

The log line shows `<NOSRV>` instead of a server name. Logs from the process also show something like:

```
[WARNING]  (8) : Server app/app1 is DOWN, reason: Layer4 connection problem, info: "Connection refused", check duration: 0ms. 0 active and 0 backup servers left. ...
[ALERT]    (8) : backend 'app' has no server available!
```

**Causes, in order of likelihood:**

1. **Every server failed its health check.** See the next section.
2. **No backend matched** and there is no `default_backend`. The frontend has nowhere to send the request.
3. Servers are in maintenance: `disabled` on the `server` line, or `disable server` from the Runtime API.
4. All servers are at `maxconn` and the request waited in the queue longer than `timeout queue`.
5. A server was UP, but connecting to it failed on every retry (the log termination state starts with `SC`). HAProxy reports this as `503` too, not `502` like Nginx.

Practice: [Lab 02](../labs/02-all-servers-down/).

---

## Server marked DOWN by health checks

Logs show `Server <backend>/<server> is DOWN, reason: ...`. The stats page shows the server in red with the last check result. The reason tells you which layer failed:

| Reason in the log | Meaning | Usual cause |
| --- | --- | --- |
| `Layer4 connection problem`, info `"Connection refused"` | TCP connect rejected | Wrong port, app not running, app listening on `127.0.0.1` only |
| `Layer4 timeout` | No answer to the TCP connect | Wrong IP, firewall, container stopped |
| `Layer7 wrong status`, with the code | HTTP check got an unexpected status | Wrong check path (404), app requires a `Host` header (400), app unhealthy (500) |
| `Layer7 timeout` | Connected, but no HTTP answer in time | App overloaded or stuck, `timeout check` too short |

**Fix:** Run the same check by hand from inside the HAProxy container. BusyBox `wget` is available in the Alpine image:

```sh
docker compose exec haproxy wget -S -O- http://app1:80/health
```

Then compare with what the config sends:

- `check port <n>` or `check addr <ip>` sends checks somewhere other than the traffic port. Is something listening there?
- `option httpchk GET /path` sends HTTP/1.0 without a `Host` header. If the app needs one, use `http-check send meth GET uri /path ver HTTP/1.1 hdr Host example.com`.
- `http-check expect status 200` rejects a `301` the app sends for `/health` → `/health/`.

---

## `504 Gateway Time-out`

The log termination state is `sH`: the server accepted the connection but did not send response headers before `timeout server` expired.

**Fix:** Find out why the backend is slow first (the `Tr` timer in the log shows how long it took). Raise the timeout only for the backend that legitimately needs it:

```haproxy
backend reports
    timeout server 5m
    server reports1 reports:8080 check
```

---

## `502 Bad Gateway`

**Cause:** The server closed the connection without answering, or sent a response HAProxy considers invalid HTTP (bad header, wrong `Content-Length`). The termination state starts with `S` (server closed) or `P` (HAProxy rejected the response).

**Fix:** Ask HAProxy what it rejected. The Runtime API keeps the raw bytes of the last invalid request and response per proxy:

```sh
docker compose exec haproxy sh -c 'echo "show errors" | nc 127.0.0.1 9999'
```

---

## WebSockets or long polling drop after exactly `timeout client` / `timeout server`

**Cause:** Once a connection is upgraded to a WebSocket, it becomes a tunnel. If `timeout tunnel` is not set, the normal client/server timeouts apply, and a quiet WebSocket is closed after `30s`.

**Fix:**

```haproxy
defaults
    timeout tunnel 1h
```

---

## Requests go to the wrong backend

**Causes:**

1. `use_backend` rules are checked **in file order, first match wins**. A broad rule (`path_beg /api`) placed above a specific one (`path_beg /api/admin`) catches its traffic.
2. A `hdr(host)` ACL does not match because the `Host` header contains a port: `admin.example.com:8080`. Strip it: `hdr(host),field(1,:)`.
3. An `http-request` rule in the frontend rewrote the path **before** `use_backend` was evaluated, so the routing ACL sees the new path. Rewrite in the backend.
4. `path_beg /api` also matches `/apiary`. Use `path_beg /api/` plus `path /api`.

Debug by adding a response header with the backend and server that answered:

```haproxy
http-response set-header X-Backend %[be_name]/%[srv_name]
```

Practice: [Lab 03](../labs/03-acl-order/).

---

## Config change has no effect

**Causes, in order of likelihood:**

1. You did not reload. `docker compose kill -s HUP haproxy` or `systemctl reload haproxy`.
2. The reload failed and the master kept the old worker. Check `docker compose logs haproxy` for alerts after the reload.
3. Docker single-file bind mount and an editor that replaces the file: the container still sees the old file. `docker compose restart haproxy`. See [operations](04-operations.md#reload-gotcha-with-docker-bind-mounts).
4. A different rule matches first. See the section above.
5. A change made through the Runtime API was lost on reload, or a Runtime API change is overriding what you expect from the file. `show servers state` shows the live state.
6. Browser cache, especially for `301` redirects. Test with `curl`.
