# Operations

Commands are shown for Docker Compose (this repo) and native installs.

## Start / stop / check / reload

| Action | Docker Compose | Native (systemd) | Signal to master |
| --- | --- | --- | --- |
| Start | `docker compose up -d` | `sudo systemctl start haproxy` | |
| Check config | `docker compose exec haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg` | `sudo haproxy -c -f /etc/haproxy/haproxy.cfg` | |
| Check config (container keeps crashing) | `docker compose run --rm haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg` | | |
| Reload config | `docker compose kill -s HUP haproxy` | `sudo systemctl reload haproxy` | `HUP` or `USR2` |
| Graceful stop | `docker compose stop` | `sudo systemctl stop haproxy` | `USR1` (soft stop) |
| Fast stop | `docker compose kill` | `sudo systemctl kill haproxy` | `TERM` |
| Restart (brief outage) | `docker compose restart haproxy` | `sudo systemctl restart haproxy` | |

### `haproxy -c -f`

```sh
haproxy -c -f /etc/haproxy/haproxy.cfg
```

`-c` parses the config, resolves server names, checks every reference (backends named in `use_backend`, certificate files...), prints warnings and errors, then exits without opening any port. On success it prints:

```
Configuration file is valid
```

Exit code is `0` when valid, non-zero otherwise, so it works in CI and in scripts:

```sh
haproxy -c -f haproxy.cfg && systemctl reload haproxy
```

You can pass `-f` several times or point it at a directory; files are loaded in order as if they were one file.

### How reload works

**Master-worker mode** (`-W`, or `-Ws` under systemd; used by the Docker image and by modern distro packages):

1. You send `SIGUSR2` or `SIGHUP` to the master (or `systemctl reload`).
2. The master re-reads the config and starts a new worker.
3. If the new config is invalid, the master logs the errors and **keeps the old worker running**.
4. If it is valid, the old worker stops accepting new connections, finishes the ones it has, and exits.

**Legacy mode** (no master process): you start a second HAProxy and tell it which old processes to replace.

```sh
haproxy -f /etc/haproxy/haproxy.cfg -p /run/haproxy.pid -sf $(cat /run/haproxy.pid)
```

- `-sf <pids>`: "soft finish". The new process starts, then asks the old ones to stop listening and exit once their connections are done.
- `-st <pids>`: "terminate". The old processes are killed immediately, dropping their connections.

You will still see `-sf` in older scripts and init files. Master-worker mode does the same thing for you.

### Reload gotcha with Docker bind mounts

This repo mounts a single file: `./haproxy.cfg:/usr/local/etc/haproxy/haproxy.cfg:ro`. Many editors (vim, some IDEs) save by writing a new file and renaming it over the old one. The container is still attached to the **old** file, so a `HUP` reload reads the old config and your change seems to have no effect.

If that happens, use `docker compose restart haproxy`: the mount is set up again on container start and sees the new file. Restart drops open connections, which is fine for learning. In production, mount a directory instead of a single file, or bake the config into the image.

## Stats page

A built-in HTML dashboard: every frontend, backend and server, with status, sessions, bytes, errors, health check results and response times.

```haproxy
frontend stats
    bind :8404
    stats enable
    stats uri /stats
    stats refresh 10s
    # stats auth admin:change-me      # basic auth, strongly recommended
    # stats admin if TRUE             # show buttons to change server state (needs auth!)
```

- HTML: <http://localhost:8404/stats>
- CSV (for scripts): <http://localhost:8404/stats;csv>

Colors on the page: green = UP, red = DOWN, yellow/orange = going up/down (between `rise`/`fall` thresholds), brown/blue = maintenance or drain.

Never expose the stats page publicly without `stats auth`. It reveals your internal server names and addresses.

### Prometheus

Most builds (including the official image) include a Prometheus exporter. Check with `haproxy -vv | grep -i prometheus`, then:

```haproxy
frontend stats
    bind :8404
    http-request use-service prometheus-exporter if { path /metrics }
    stats enable
    stats uri /stats
```

## Runtime API

The Runtime API lets you inspect and change the running process **without a reload**: disable a server for maintenance, change weights, read stats, clear stick tables.

Enable it in `global`:

```haproxy
global
    # Unix socket (native installs, or a shared volume in Docker):
    stats socket /var/lib/haproxy/admin.sock mode 660 level admin
    # Or a TCP socket bound to localhost inside the container (used in this repo):
    stats socket ipv4@127.0.0.1:9999 level admin
```

`level admin` allows changes; `level operator` allows enabling/disabling servers; `level user` is read-only.

Send commands:

```sh
# Native, Unix socket (install socat first)
echo "show info" | sudo socat stdio /var/lib/haproxy/admin.sock

# Docker, TCP socket on 127.0.0.1:9999 inside the container.
# The official image has no socat, but the Alpine variant includes BusyBox nc.
docker compose exec haproxy sh -c 'echo "show info" | nc 127.0.0.1 9999'
```

Each connection runs one command and closes. Several commands can be sent at once separated by `;`: `echo "show info; show stat"`.

| Command | What it does |
| --- | --- |
| `help` | List every command your version supports |
| `show info` | Version, uptime, process-wide counters |
| `show stat` | Same data as the stats page, in CSV |
| `show servers state` | Every server: address, admin state, health, weight |
| `show backend` | List backend names |
| `disable server <backend>/<server>` | Put a server in maintenance: no new traffic, no checks |
| `enable server <backend>/<server>` | Take it out of maintenance |
| `set server <backend>/<server> state drain` | Stop sending new connections, let existing ones (and sticky users) finish |
| `set server <backend>/<server> state ready` | Back to normal |
| `set server <backend>/<server> weight 50` | Change the server's weight |
| `set server <backend>/<server> addr 10.0.0.9 port 8080` | Point a server at a new address |
| `show errors` | Last invalid requests/responses HAProxy rejected, with the raw bytes. Gold for debugging `400` and `502`. |
| `show table` / `show table <name>` | Stick tables and their entries |
| `show sess` | Current sessions (connections) |

Read a short summary of `show stat` (columns 1, 2 and 18 are proxy, server, status):

```sh
docker compose exec haproxy sh -c 'echo "show stat" | nc 127.0.0.1 9999' | cut -d, -f1,2,18
```

Runtime changes are **lost on reload or restart**. Make the same change in `haproxy.cfg` if it must stick.

Typical zero-downtime deploy of one server:

```sh
set server app/app1 state drain     # stop new traffic
# wait until its sessions reach 0 on the stats page
disable server app/app1             # maintenance
# deploy the new version on app1
enable server app/app1              # health checks resume, server comes back when UP
```

## Logs

HAProxy never writes log files directly. It sends lines to a syslog target. In containers, send them to stdout:

```haproxy
global
    log stdout format raw local0       # raw = no syslog header, just the line

defaults
    log global                         # each proxy uses the global log target
    option httplog                     # detailed HTTP format (use `option tcplog` for mode tcp)
```

On native installs, the package usually configures `log /dev/log local0` and rsyslog writes `/var/log/haproxy.log`, or the lines end up in the journal (`journalctl -u haproxy`).

### Reading an HTTP log line

```
172.18.0.1:41234 [21/Dec/2026:10:15:32.481] web app/app2 0/0/1/2/3 200 412 - - ---- 1/1/0/0/0 0/0 "GET /api/users HTTP/1.1"
│                 │                          │   │        │         │   │           │    │         │   └ request line
│                 │                          │   │        │         │   │           │    │         └ server queue / backend queue
│                 │                          │   │        │         │   │           │    └ connections: process/frontend/backend/server/retries
│                 │                          │   │        │         │   │           └ termination state (---- = normal)
│                 │                          │   │        │         │   └ bytes sent to client
│                 │                          │   │        │         └ status code
│                 │                          │   │        └ timers in ms: TR/Tw/Tc/Tr/Ta
│                 │                          │   └ backend/server that handled it
│                 │                          └ frontend (a "~" suffix means the client used TLS)
│                 └ accept date
└ client IP:port
```

Timers, in milliseconds:

| Timer | Meaning | Large value means |
| --- | --- | --- |
| `TR` | Time to receive the full request from the client | Slow client or network |
| `Tw` | Time waiting in a queue | Servers at `maxconn` |
| `Tc` | Time to connect to the server | Network or overloaded server |
| `Tr` | Time for the server to send response headers | **Slow application** |
| `Ta` | Total active time of the request | |

`-1` means that step never happened (for example `Tc` is `-1` when no connection was made).

The **termination state** tells you who ended the request and when. First character: who.

| Char | Meaning |
| --- | --- |
| `-` | Normal completion |
| `C` | Client aborted |
| `S` | Server aborted, refused, or sent an error |
| `P` | HAProxy blocked it (deny rule, invalid response...) |
| `L` | HAProxy answered locally (redirect, `http-request return`, stats page) |
| `R` | Resource limit hit (memory, sockets) |
| `I` | Internal error |
| `D` | Server was marked DOWN while the request was in flight |
| `K` | Killed by an administrator |
| `c` | Client-side timeout |
| `s` | Server-side timeout |

Second character: at which step.

| Char | Step |
| --- | --- |
| `R` | Waiting for the client's request |
| `Q` | Waiting in a queue |
| `C` | Connecting to the server |
| `H` | Waiting for / receiving response headers |
| `D` | Transferring data |
| `L` | Sending the last data to the client |
| `T` | Tarpit |

Examples: `sH` = server took too long to answer (timeout server, `504`). `SC` = connection to the server refused or failed. `cD` = client went silent during transfer. `CD` = client closed the connection early.

A server field of `<NOSRV>` means no server was chosen: every server was DOWN, or no backend matched.

```sh
docker compose logs -f haproxy                     # follow
docker compose logs --no-log-prefix haproxy | awk '$6 != 200'                              # rough: everything that was not a 200
docker compose logs --no-log-prefix haproxy | awk '{print $6}' | sort | uniq -c | sort -rn  # count by status code
```

Health check state changes (`Server app/app1 is DOWN...`, `...is UP`) are also printed to stderr by the process, so they show up in `docker compose logs` too.

## Upgrading safely

1. Read the release notes for your target branch on <https://www.haproxy.org/> for removed or changed keywords.
2. Check your current config with the **new** binary:
   ```sh
   docker run --rm -v "$PWD/haproxy.cfg:/usr/local/etc/haproxy/haproxy.cfg:ro" haproxy:<new-tag> \
     haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg
   ```
   Server names that only resolve inside your Compose network will fail here; add `init-addr last,libc,none` to `default-server`, or run the check with `docker compose run`.
3. Roll out. In Docker: change the tag, `docker compose up -d`.
4. Watch logs and the stats page (5xx counts, servers DOWN) for a few minutes.

Pin image tags in production (`haproxy:3.2-alpine` or an exact version), not `lts` or `latest`, so upgrades only happen when you decide.
