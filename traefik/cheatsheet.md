# Traefik Cheatsheet

## Commands

| Command | What it does |
| --- | --- |
| `traefik version` | Version, Go version, build date |
| `traefik --help` | All static options as CLI flags |
| `traefik healthcheck --ping` | Exit 0 if Traefik answers `/ping` (for Docker `healthcheck:`) |
| `docker run --rm traefik:v3.6 version` | Version in Docker |
| `docker compose logs -f traefik` | Follow Traefik log + access log |
| `docker compose up -d <app>` | Apply changed labels (recreates the container; Traefik picks it up) |
| `docker compose up -d --force-recreate traefik` | Apply changed **static** config |
| `docker compose exec traefik wget -qO- http://<app>:<port>/` | Test a backend from inside Traefik's container |
| `docker inspect <c> --format '{{json .Config.Labels}}'` | Labels Traefik actually sees |
| `docker inspect <c> --format '{{json .Config.ExposedPorts}}'` | Ports Traefik may auto-pick from |

## API (with `--api.insecure=true`, port 8081 in this repo)

| Command | Shows |
| --- | --- |
| `curl -s localhost:8081/api/overview` | Counts, errors, warnings |
| `curl -s localhost:8081/api/http/routers \| jq '.[] \| {name, rule, status}'` | All routers |
| `curl -s localhost:8081/api/http/routers/<name>@docker` | One router: rule, middlewares, error |
| `curl -s localhost:8081/api/http/services/<name>@docker \| jq '.loadBalancer.servers, .serverStatus'` | Backend URLs and health |
| `curl -s localhost:8081/api/http/middlewares \| jq '.[] \| {name, usedBy}'` | Middlewares and the routers using them |
| `curl -s localhost:8081/ping` | `OK` if Traefik is up (needs `--ping=true`) |
| <http://localhost:8081/dashboard/> | Dashboard (trailing `/` required) |

## Debugging with curl

| Command | Shows |
| --- | --- |
| `curl -i -H 'Host: app.localhost' http://localhost:8080/` | Test a `Host` rule without DNS |
| `curl http://app.localhost:8080/` | Same; modern curl resolves `*.localhost` itself |
| `curl -v --resolve example.com:443:127.0.0.1 https://example.com/` | Test HTTPS for a domain locally |
| `curl -s -D - -o /dev/null URL` | Response headers of a GET |
| `curl -u user:pass URL` | Basic auth |
| `curl -c jar -b jar URL` | Keep cookies (sticky sessions) |

## Static config (CLI flags)

```yaml
command:
  - --entrypoints.web.address=:80
  - --entrypoints.websecure.address=:443
  - --entrypoints.web.http.redirections.entrypoint.to=websecure
  - --entrypoints.web.http.redirections.entrypoint.scheme=https
  - --providers.docker=true
  - --providers.docker.exposedbydefault=false
  - --providers.docker.network=proxy
  - --providers.file.directory=/etc/traefik/dynamic
  - --api.dashboard=true
  - --ping=true
  - --metrics.prometheus=true
  - --log.level=INFO
  - --accesslog=true
  - --certificatesresolvers.le.acme.email=you@example.com
  - --certificatesresolvers.le.acme.storage=/letsencrypt/acme.json
  - --certificatesresolvers.le.acme.httpchallenge.entrypoint=web
```

## Labels: snippets

### Minimal router

```yaml
labels:
  - "traefik.enable=true"
  - "traefik.http.routers.app.rule=Host(`app.example.com`)"
  - "traefik.http.routers.app.entrypoints=web"
  - "traefik.http.services.app.loadbalancer.server.port=3000"
```

### HTTPS with Let's Encrypt

```yaml
  - "traefik.http.routers.app.entrypoints=websecure"
  - "traefik.http.routers.app.tls.certresolver=le"
```

### Strip a path prefix

```yaml
  - "traefik.http.routers.api.rule=Host(`example.com`) && PathPrefix(`/api`)"
  - "traefik.http.routers.api.middlewares=strip-api"
  - "traefik.http.middlewares.strip-api.stripprefix.prefixes=/api"
```

### Basic auth (`$` doubled in Compose files)

```yaml
  - "traefik.http.middlewares.auth.basicauth.users=admin:$$2y$$05$$..."
  - "traefik.http.routers.app.middlewares=auth"
```

```sh
htpasswd -nbB admin secret | sed -e 's/\$/\$\$/g'
```

### Rate limit

```yaml
  - "traefik.http.middlewares.limit.ratelimit.average=100"
  - "traefik.http.middlewares.limit.ratelimit.burst=50"
```

### Security headers

```yaml
  - "traefik.http.middlewares.sec.headers.stsseconds=31536000"
  - "traefik.http.middlewares.sec.headers.framedeny=true"
  - "traefik.http.middlewares.sec.headers.contenttypenosniff=true"
  - "traefik.http.middlewares.sec.headers.referrerpolicy=strict-origin-when-cross-origin"
```

### Redirect www to apex

```yaml
  - "traefik.http.middlewares.www-to-apex.redirectregex.regex=^https://www\\.(.+)"
  - "traefik.http.middlewares.www-to-apex.redirectregex.replacement=https://$${1}"
  - "traefik.http.middlewares.www-to-apex.redirectregex.permanent=true"
```

(`\\.` because YAML double-quoted strings need `\\` for one `\`; `$${1}` because of Compose interpolation.)

### Chain

```yaml
  - "traefik.http.middlewares.secure.chain.middlewares=auth,sec,limit"
  - "traefik.http.routers.app.middlewares=secure"
```

### Middleware from another provider

```yaml
  - "traefik.http.routers.app.middlewares=sec@file"
```

### Load balancing: sticky + health check

```yaml
  - "traefik.http.services.app.loadbalancer.sticky.cookie=true"
  - "traefik.http.services.app.loadbalancer.sticky.cookie.name=lb"
  - "traefik.http.services.app.loadbalancer.healthcheck.path=/health"
  - "traefik.http.services.app.loadbalancer.healthcheck.interval=10s"
```

### Several services on one container

```yaml
  - "traefik.http.routers.web.rule=Host(`example.com`)"
  - "traefik.http.routers.web.service=web"
  - "traefik.http.services.web.loadbalancer.server.port=80"
  - "traefik.http.routers.admin.rule=Host(`admin.example.com`)"
  - "traefik.http.routers.admin.service=admin"
  - "traefik.http.services.admin.loadbalancer.server.port=8080"
```

### Container on several networks

```yaml
  - "traefik.docker.network=proxy"
```

### Secure dashboard

```yaml
  - "traefik.http.routers.dashboard.rule=Host(`traefik.example.com`)"
  - "traefik.http.routers.dashboard.service=api@internal"
  - "traefik.http.routers.dashboard.middlewares=auth"
  - "traefik.http.routers.dashboard.tls.certresolver=le"
```

## File provider: snippets

### Route to a non-container backend

```yaml
http:
  routers:
    legacy:
      rule: "Host(`legacy.example.com`)"
      service: legacy
  services:
    legacy:
      loadBalancer:
        servers:
          - url: "http://10.0.0.5:8080"
```

### Certificates

```yaml
tls:
  certificates:
    - certFile: /certs/example.com.crt
      keyFile: /certs/example.com.key
```

### Canary: 90 / 10

```yaml
http:
  services:
    app:
      weighted:
        services:
          - name: app-v1@docker
            weight: 9
          - name: app-v2@docker
            weight: 1
```

## Rule matchers (v3)

| Matcher | Example |
| --- | --- |
| `Host` | `` Host(`example.com`) `` |
| `HostRegexp` | `` HostRegexp(`^.+\.example\.com$`) `` |
| `Path` / `PathPrefix` / `PathRegexp` | `` PathPrefix(`/api`) `` |
| `Method` | `` Method(`GET`) `` |
| `Header` / `HeaderRegexp` | `` Header(`X-Canary`, `1`) `` |
| `Query` / `QueryRegexp` | `` Query(`debug`, `1`) `` |
| `ClientIP` | `` ClientIP(`10.0.0.0/8`) `` |
| Operators | `&&`, `\|\|`, `!`, `( )` |

Default priority = length of the rule string. Higher wins.

## Status codes you will see

| Code | From Traefik usually means |
| --- | --- |
| `301` / `308` | Entrypoint redirect or `redirectScheme`/`redirectRegex` middleware |
| `401` | `basicAuth` / `forwardAuth` rejected the request |
| `404` + `404 page not found` | **No router matched** (or the router is disabled by an error) |
| `404` with an app-style page | Router matched; the backend has no such path (prefix not stripped?) |
| `429` | `rateLimit` |
| `499` | Client closed the connection before the response (access log only) |
| `500` | Internal error, e.g. a misconfigured middleware. Check the Traefik log. |
| `502` | Backend refused the connection or sent an invalid response (wrong port?) |
| `503` | Service has no healthy server left |
| `504` | Backend unreachable until timeout (wrong network?) or too slow |
