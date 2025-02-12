# Operations

Commands are shown for Docker Compose (this repo) and native installs.

## Start / stop / reload

| Action | Docker Compose | Native (systemd) | Signal |
| --- | --- | --- | --- |
| Start | `docker compose up -d` | `sudo systemctl start nginx` | |
| Test config | `docker compose exec nginx nginx -t` | `sudo nginx -t` | |
| Reload config | `docker compose exec nginx nginx -s reload` | `sudo systemctl reload nginx` | `HUP` |
| Graceful stop | `docker compose stop` | `sudo systemctl stop nginx` | `QUIT` |
| Fast stop | `docker compose kill` | `sudo nginx -s stop` | `TERM` |
| Reopen log files | `docker compose exec nginx nginx -s reopen` | `sudo nginx -s reopen` | `USR1` |

**Reload, don't restart.** Reload keeps serving traffic: the master validates the new config, starts new workers, and old workers finish in-flight requests. If the new config is invalid, the master keeps the old one and logs an error.

Safe habit:

```sh
nginx -t && nginx -s reload
```

## Logs

### Access log

One line per request. Default `combined` format:

```
172.18.0.1 - - [21/Dec/2026:10:15:32 +0000] "GET /about.html HTTP/1.1" 200 512 "-" "curl/8.5.0"
│                │                            │                          │   │   │     └ User-Agent
│                │                            │                          │   │   └ Referer
│                │                            │                          │   └ bytes sent
│                │                            │                          └ status
│                │                            └ request line
│                └ time
└ client IP
```

Custom format with timing (useful for finding slow endpoints):

```nginx
log_format timed '$remote_addr "$request" $status $body_bytes_sent '
                 'rt=$request_time urt=$upstream_response_time';
access_log /var/log/nginx/access.log timed;
```

- `$request_time`: total time Nginx spent on the request, in seconds
- `$upstream_response_time`: time the backend took. If this is close to `$request_time`, the backend is the slow part.

### Error log

```nginx
error_log /var/log/nginx/error.log warn;
```

Levels, most to least verbose: `debug`, `info`, `notice`, `warn`, `error`, `crit`, `alert`, `emerg`.

The error log is where 502/504 causes are written. Read it first when something fails.

### Reading logs

```sh
docker compose logs -f nginx                # Docker: both logs
sudo tail -f /var/log/nginx/error.log       # native
sudo awk '{print $9}' /var/log/nginx/access.log | sort | uniq -c | sort -rn   # count by status code
```

## Health checks

Cheap endpoint for load balancers and uptime monitors:

```nginx
location = /healthz {
    access_log off;
    return 200 "ok\n";
}
```

Built-in metrics (`stub_status` module, included in the official image):

```nginx
location = /nginx_status {
    stub_status;
    allow 127.0.0.1;
    deny all;
}
```

```
Active connections: 2
server accepts handled requests
 120 120 340
Reading: 0 Writing: 1 Waiting: 1
```

## Inspecting the running config

```sh
nginx -T                     # full merged config, all includes expanded
nginx -T | grep -n listen    # find every listen directive
```

## Upgrading safely

1. Read the [changelog](https://nginx.org/en/CHANGES) for removed or changed directives.
2. Run `nginx -t` with the **new** binary against your current config:
   ```sh
   docker run --rm -v "$PWD/nginx.conf:/etc/nginx/conf.d/default.conf:ro" nginx:<new-tag> nginx -t
   ```
3. Roll out. In Docker: change the tag, `docker compose up -d`.
4. Watch the error log and 5xx rate for a few minutes.

Pin image tags in production (`nginx:1.x.y-alpine`), not `stable` or `latest`, so upgrades only happen when you decide.
