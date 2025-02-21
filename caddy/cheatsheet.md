# Caddy Cheatsheet

## Commands

| Command | What it does |
| --- | --- |
| `caddy validate --config Caddyfile` | Adapt and provision the config without starting it |
| `caddy adapt --config Caddyfile --pretty` | Print the JSON a Caddyfile turns into |
| `caddy fmt --diff Caddyfile` | Show formatting changes |
| `caddy fmt --overwrite Caddyfile` | Format the file in place |
| `caddy run --config Caddyfile` | Run in the foreground |
| `caddy run --config Caddyfile --watch` | Run and reload on file change (development) |
| `caddy start` / `caddy stop` | Run in the background / stop it |
| `caddy reload --config Caddyfile` | Load new config into the running instance (via admin API) |
| `caddy reload --config Caddyfile --force` | Reload even if the config is unchanged |
| `caddy version` / `caddy list-modules` | Version / compiled-in modules |
| `caddy environ` | Environment, including data and config dirs |
| `caddy hash-password` | Hash a password for `basic_auth` |
| `caddy trust` / `caddy untrust` | Install / remove the local CA root in the system trust store |
| `caddy file-server --listen :8080 --browse` | Serve the current directory, no config file |
| `caddy reverse-proxy --from :8080 --to localhost:3000` | Quick reverse proxy, no config file |
| `systemctl reload caddy` | Reload via systemd |
| `docker compose exec -w /etc/caddy caddy caddy reload` | Reload in this repo |
| `docker compose run --rm caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile` | Validate when the container keeps crashing |
| `docker compose logs -f caddy` | Follow logs |

## Admin API (inside the container)

| Command | Shows |
| --- | --- |
| `wget -qO- localhost:2019/config/` | Running config (JSON) |
| `wget -qO- localhost:2019/reverse_proxy/upstreams` | Upstreams, active requests, failures |
| `wget -qO- localhost:2019/pki/ca/local` | Local CA details |
| `wget -qO- localhost:2019/metrics` | Prometheus metrics |

Prefix with `docker compose exec caddy`. Never publish port 2019.

## Debugging with curl

| Command | Shows |
| --- | --- |
| `curl -I URL` | Response headers only |
| `curl -i URL` | Headers + body |
| `curl -v URL` | Full request/response, TLS handshake |
| `curl -s -D - -o /dev/null -H 'Accept-Encoding: gzip' URL` | Headers of a real GET, to check compression |
| `curl -H 'Host: example.com' http://localhost:8080` | Test a site address without DNS (HTTP) |
| `curl --resolve example.com:8443:127.0.0.1 https://example.com:8443` | Test HTTPS for a name locally |
| `curl --cacert root.crt https://localhost:8443` | Trust Caddy's local CA for one request |
| `curl -w '%{http_code} %{time_total}\n' -o /dev/null -s URL` | Status + total time |

## Snippets

### Static site

```caddy
example.com {
	root * /srv
	encode zstd gzip
	file_server
}
```

### Single-page app (React, Vue, Angular)

```caddy
root * /srv
try_files {path} /index.html
file_server
```

### Reverse proxy

```caddy
example.com {
	reverse_proxy app:3000
}
```

Host and `X-Forwarded-For/Proto/Host` are sent by default.

### Strip path prefix

```caddy
handle_path /api/* {
	reverse_proxy app:3000      # /api/x -> /x
}
```

### Several apps on one site

```caddy
example.com {
	handle_path /api/* {
		reverse_proxy api:3000
	}
	handle /admin/* {
		reverse_proxy admin:8000
	}
	handle {
		root * /srv
		file_server
	}
}
```

### Load balancing

```caddy
reverse_proxy app1:3000 app2:3000 app3:3000 {
	lb_policy least_conn
	lb_try_duration 5s
	health_uri /healthz
	health_interval 10s
	fail_duration 30s
}
```

### Plain HTTP only (no automatic HTTPS)

```caddy
http://example.com {
	reverse_proxy app:3000
}
```

Or `:80 { ... }` to answer any host.

### Local HTTPS

```caddy
{
	local_certs
}
localhost {
	reverse_proxy app:3000
}
```

Or `tls internal` inside one site.

### Redirect www to apex

```caddy
www.example.com {
	redir https://example.com{uri} permanent
}
```

### Redirect a path

```caddy
redir /old-page /new-page 301
```

### Health check

```caddy
handle /healthz {
	respond "ok" 200
}
```

### Security headers

```caddy
header {
	Strict-Transport-Security "max-age=31536000"
	X-Content-Type-Options nosniff
	Referrer-Policy strict-origin-when-cross-origin
	-Server
}
```

### Basic auth

```sh
caddy hash-password --plaintext 'secret'
```

```caddy
basic_auth /admin/* {
	alice <hash from above>
}
```

`basicauth` before Caddy 2.8.

### Restrict by IP

```caddy
@blocked not remote_ip 10.0.0.0/8
respond @blocked "forbidden" 403
```

### Upload size

```caddy
request_body {
	max_size 50MB
}
```

### Access log

```caddy
log {
	output stdout
	format json
}
```

### Snippets and import

```caddy
(common) {
	encode zstd gzip
	log
}
example.com {
	import common
	reverse_proxy app:3000
}
```

## Directive order (abridged)

```
root → header → redir → rewrite → uri → try_files → basic_auth → request_header
→ encode → templates → handle → handle_path → route → abort → error → respond
→ reverse_proxy → php_fastcgi → file_server
```

File order does **not** matter at the top level of a site block. Use `handle` for mutually exclusive branches, `route` for exact written order.

## Matchers

| Syntax | Matches |
| --- | --- |
| (none) or `*` | Everything |
| `/path` | Exactly `/path` |
| `/path/*` | `/path/` and below (not `/path`) |
| `@name` | Named matcher: `@name path /a/* /b/*`, `@post method POST` |
| `not ...` | Inside a named matcher: invert |

## Useful placeholders

| Placeholder | Value |
| --- | --- |
| `{host}` | Host name, no port |
| `{hostport}` | Host and port as sent |
| `{uri}` | Path + query string |
| `{path}` | Path only |
| `{query}` | Query string |
| `{method}` | Request method |
| `{scheme}` | `http` or `https` |
| `{remote_host}` | Client IP |
| `{header.User-Agent}` | Any request header |
| `{err.status_code}` | Error status, in `handle_errors` |
| `{http.reverse_proxy.upstream.hostport}` | Upstream that served the request, in `reverse_proxy` |
| `{$ENV_VAR}` | Environment variable, at parse time |
| `{env.ENV_VAR}` | Environment variable, at runtime |

## Status codes you will see

| Code | From Caddy usually means |
| --- | --- |
| `200` with empty body | Request matched nothing that responds (no `file_server`, `respond`, or `reverse_proxy` ran) |
| `301` / `302` / `308` | Your `redir`, or (`308`) the automatic HTTP to HTTPS redirect |
| `401` | `basic_auth` |
| `403` | Your own `respond ... 403`, or Caddy cannot read the file (permissions) |
| `404` | File not under `root`, or a matcher did not match what you expected |
| `413` | Body larger than `request_body max_size` |
| `502` | Backend refused, not resolvable, or crashed (see log for the dial error) |
| `503` | `no upstreams available`: all backends marked unhealthy |
| `504` | Backend timed out (connect or response timeout) |
