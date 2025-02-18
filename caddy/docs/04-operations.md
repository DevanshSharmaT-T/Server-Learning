# Operations

Commands are shown for Docker Compose (this repo) and native installs. In this repo the Compose service is always called `caddy`.

## Start / stop / reload

| Action | Docker Compose | Native (systemd) | Plain binary |
| --- | --- | --- | --- |
| Start | `docker compose up -d` | `sudo systemctl start caddy` | `caddy run` (foreground) or `caddy start` (background) |
| Validate config | `docker compose exec caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile` | `caddy validate --config /etc/caddy/Caddyfile` | same |
| Reload config | `docker compose exec -w /etc/caddy caddy caddy reload` | `sudo systemctl reload caddy` | `caddy reload` |
| Stop | `docker compose stop` | `sudo systemctl stop caddy` | `caddy stop` or `Ctrl+C` |
| Format Caddyfile | `docker compose exec caddy caddy fmt --diff /etc/caddy/Caddyfile` | `caddy fmt --overwrite /etc/caddy/Caddyfile` | same |
| Show JSON | `docker compose exec caddy caddy adapt --config /etc/caddy/Caddyfile --pretty` | `caddy adapt --config /etc/caddy/Caddyfile --pretty` | same |

`-w /etc/caddy` sets the working directory. `caddy reload` with no `--config` looks for a file called `Caddyfile` in the current directory, which is why the Docker image docs use that form. Spelling it out also works:

```sh
docker compose exec caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
```

### How reload works

`caddy reload` does not send a signal. It adapts the Caddyfile to JSON and `POST`s it to the admin API of the running instance (`localhost:2019/load`). The running process then:

1. Provisions the new config completely.
2. If that fails, keeps running the old config and returns the error to `caddy reload`, which prints it and exits non-zero.
3. If it succeeds, switches over. Requests in flight finish on the old config. No connections are dropped.

Consequences:

- **Reload needs the admin API.** If you set `admin off`, `caddy reload` cannot reach anything; you must restart instead.
- A failed reload is safe: your site stays up on the previous config. Read the error, fix, reload again.
- `caddy reload` skips the reload if the new config is identical to the current one. `caddy reload --force` reloads anyway (useful after a certificate file on disk changed).

Safe habit:

```sh
caddy validate --config /etc/caddy/Caddyfile && caddy reload --config /etc/caddy/Caddyfile
```

### `caddy run` vs `caddy start`

| Command | Runs in | Use |
| --- | --- | --- |
| `caddy run` | Foreground, logs to the terminal | Docker, systemd, development |
| `caddy start` | Background, returns immediately | Quick experiments on a laptop |
| `caddy run --watch` | Foreground, reloads when the config file changes | Development only |

Docker and systemd both expect a foreground process, so the image and the package both use `caddy run`.

## Formatting

```sh
caddy fmt Caddyfile               # print formatted version
caddy fmt --diff Caddyfile        # show what would change
caddy fmt --overwrite Caddyfile   # rewrite the file in place
```

If the file is not formatted, Caddy logs a warning at startup that tells you to run `caddy fmt --overwrite`. It is only a warning; the config still loads.

In this repo the Caddyfile is mounted read-only (`:ro`), so `--overwrite` inside the container fails. Either use `--diff` inside the container and fix by hand, or run the formatter on your machine with a throwaway container:

```sh
docker run --rm -v "$PWD/Caddyfile:/Caddyfile" caddy:2-alpine caddy fmt --overwrite /Caddyfile
```

## Logs

Caddy writes two kinds of logs:

| Log | Default | Contains |
| --- | --- | --- |
| Runtime log | On, to stderr | Startup, config loads, certificate activity, errors such as failed upstream connections |
| Access log | **Off** | One entry per request. Enable per site with the `log` directive. |

### Access log

```caddy
:80 {
	log {
		output stdout
		format json
	}
	reverse_proxy app:80
}
```

`log` with no block is enough to turn it on; the default output is stderr. To write to a file with rotation:

```caddy
log {
	output file /var/log/caddy/access.log {
		roll_size 10mb
		roll_keep 5
	}
}
```

Entries are JSON. Abridged:

```json
{"level":"info","logger":"http.log.access.log0","msg":"handled request",
 "request":{"remote_ip":"172.18.0.1","method":"GET","host":"localhost:8080","uri":"/api/users"},
 "duration":0.0012,"size":312,"status":200}
```

`duration` is in seconds. There is no separate "upstream time" field like Nginx's `$upstream_response_time`; for proxied requests, `duration` is dominated by the backend.

### Reading logs

```sh
docker compose logs -f caddy                     # follow everything
journalctl -u caddy -f                           # native

# Only access log entries, as "status method uri" (needs jq on your machine):
docker compose logs --no-log-prefix caddy \
  | jq -r 'select(.logger? // "" | startswith("http.log.access")) | "\(.status) \(.request.method) \(.request.uri)"'

# Count by status code:
docker compose logs --no-log-prefix caddy \
  | jq -r 'select(.logger? // "" | startswith("http.log.access")) | .status' | sort | uniq -c | sort -rn
```

When something fails, look for lines with `"level":"error"`. Proxy failures are logged by the `http.log.error` logger and include the upstream address and the Go network error (for example `connection refused`).

## The admin API

The admin API listens on `localhost:2019` **inside** the container. It is not published, and should never be. Reach it with `exec`; the Alpine image has `wget` but not `curl`:

```sh
docker compose exec caddy wget -qO- http://localhost:2019/config/                 # running config (JSON)
docker compose exec caddy wget -qO- http://localhost:2019/reverse_proxy/upstreams # backends: address, active requests, fails
docker compose exec caddy wget -qO- http://localhost:2019/pki/ca/local            # local CA info (usecase 04)
docker compose exec caddy wget -qO- http://localhost:2019/metrics                 # Prometheus metrics
```

Useful endpoints:

| Method + path | Does |
| --- | --- |
| `GET /config/` | Full current config |
| `GET /config/apps/http/servers` | Just the HTTP servers part (any JSON path works) |
| `POST /load` | Replace the whole config (what `caddy reload` uses) |
| `POST /stop` | Graceful stop |
| `GET /reverse_proxy/upstreams` | Upstream status |
| `GET /pki/ca/<id>` | Information about a CA, such as `local` |
| `GET /metrics` | Prometheus metrics |

Changes made through the API are saved to the config directory (`autosave.json`) but **not** written back to your Caddyfile. If you also manage a Caddyfile, the next `caddy reload` from the file replaces your API changes. Pick one source of truth.

## Data and config directories

| Directory (Docker) | Holds | If you lose it |
| --- | --- | --- |
| `/data` | Certificates, private keys, ACME account, the local CA's root and intermediate | Caddy requests every certificate again and creates a **new** local CA |
| `/config` | `autosave.json`: the last config loaded | Minor; only matters if you load config via the API |

**Always mount `/data` as a volume.** Without one, each `docker compose up` that recreates the container starts from an empty `/data`:

- For public domains: Caddy asks Let's Encrypt for new certificates on every recreate. Do that a few times and you hit Let's Encrypt's rate limits (a limited number of duplicate certificates per week), after which **your site cannot get a certificate at all** until the limit resets.
- For the local CA: a new root is generated, so every client that trusted the old root now sees certificate errors.

In Compose:

```yaml
services:
  caddy:
    image: caddy:2-alpine
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - caddy_data:/data
      - caddy_config:/config

volumes:
  caddy_data:
  caddy_config:
```

Named volumes survive `docker compose down`. They are removed only by `docker compose down -v` (or `docker volume rm`). Treat `caddy_data` like any other data you back up: it contains private keys.

## Edited the Caddyfile but nothing changed?

The Caddyfile is a single-file bind mount. Many editors save by writing a new file and renaming it over the old one. The container is still attached to the **old** file, so `caddy reload` reads the old content and reports nothing to do.

Check what the container sees:

```sh
docker compose exec caddy cat /etc/caddy/Caddyfile
```

If it is stale, recreate the container (it picks up the current file):

```sh
docker compose up -d --force-recreate caddy
```

Mounting the **directory** that contains the Caddyfile (for example `./conf:/etc/caddy`) avoids this problem entirely.

## Health checks

Cheap endpoint for load balancers and uptime monitors:

```caddy
handle /healthz {
	respond "ok" 200
}
```

Exclude it from the access log with `log_skip /healthz` (Caddy 2.8+; older versions use `skip_log`).

Metrics: Caddy exposes Prometheus metrics on the admin API at `/metrics`. To serve them on a site instead (for a Prometheus server on another host), use the `metrics` directive on a protected path.

## Upgrading safely

1. Read the [release notes](https://github.com/caddyserver/caddy/releases) for removed or renamed directives (for example `basicauth` became `basic_auth` in 2.8).
2. Validate your current Caddyfile with the **new** image:
   ```sh
   docker run --rm -v "$PWD/Caddyfile:/etc/caddy/Caddyfile:ro" caddy:<new-tag> caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
   ```
3. Roll out. In Docker: change the tag, `docker compose up -d`. The `/data` volume carries certificates over.
4. Watch the logs for errors and the 5xx rate for a few minutes.

Pin image tags in production (`caddy:2.x.y-alpine`), not `2` or `latest`, so upgrades only happen when you decide.
