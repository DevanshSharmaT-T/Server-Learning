# Config Anatomy

Traefik has two kinds of configuration (see [core concepts](02-core-concepts.md#static-vs-dynamic-configuration)):

- **Static**: entrypoints, providers, dashboard, logs. Set once at startup.
- **Dynamic**: routers, middlewares, services, TLS certificates. Supplied by providers, updated live.

This page shows the syntax of each.

## Static configuration

There are three ways to write static configuration. They are **mutually exclusive**: Traefik uses only one source and does not merge them. It checks in this order:

1. A config file: the one given with `--configFile=...`, or `traefik.yml` found in a default location such as `/etc/traefik/`. If one is found, **all other flags are ignored**.
2. Otherwise, CLI flags.
3. Otherwise, environment variables.

So "I added a flag and nothing changed" often means a `traefik.yml` is being picked up. Pick one source per deployment.

### 1. CLI flags (usecases 01–03)

```yaml
# docker-compose.yml
services:
  traefik:
    image: traefik:v3.6
    command:
      - --entrypoints.web.address=:80
      - --providers.docker=true
      - --providers.docker.exposedbydefault=false
      - --api.insecure=true
      - --log.level=INFO
      - --accesslog=true
```

Each flag is a path into the configuration tree, joined with dots. Flag names are case-insensitive: `--providers.docker.exposedByDefault` and `--providers.docker.exposedbydefault` are the same.

### 2. `traefik.yml` file (usecase 04)

The same settings as a file:

```yaml
# /etc/traefik/traefik.yml
entryPoints:
  web:
    address: ":80"

providers:
  docker:
    exposedByDefault: false

api:
  insecure: true

log:
  level: INFO

accessLog: {}       # an empty block turns a feature on with default settings
```

Mount it at `/etc/traefik/traefik.yml` and start Traefik with no flags. A file is easier to review once you have more than a handful of options.

### 3. Environment variables

```sh
TRAEFIK_ENTRYPOINTS_WEB_ADDRESS=:80
TRAEFIK_PROVIDERS_DOCKER_EXPOSEDBYDEFAULT=false
```

Same paths, upper-case, `_` instead of `.`, prefixed with `TRAEFIK_`. Rarely the best choice; mentioned so you recognise it.

### Static sections you will use

| Section | Purpose | Example flag |
| --- | --- | --- |
| `entryPoints` | Ports to listen on, HTTP→HTTPS redirects | `--entrypoints.web.address=:80` |
| `providers` | Where dynamic config comes from | `--providers.docker=true` |
| `api` | Dashboard and REST API | `--api.insecure=true` |
| `log` | Traefik's own log: level, format | `--log.level=DEBUG` |
| `accessLog` | One line per request | `--accesslog=true` |
| `ping` | Health endpoint for Traefik itself | `--ping=true` |
| `metrics` | Prometheus, Datadog, OpenTelemetry... | `--metrics.prometheus=true` |
| `certificatesResolvers` | Automatic certificates (Let's Encrypt) | `--certificatesresolvers.le.acme.email=...` |

## Dynamic configuration

### Docker labels

Labels on a container are the most common way to configure Traefik. Every label is a path into the dynamic configuration tree:

```
traefik.http.routers.shop.rule=Host(`shop.localhost`)
│       │    │       │    │    └ value
│       │    │       │    └ option
│       │    │       └ name you choose
│       │    └ object type: routers | services | middlewares
│       └ protocol: http | tcp | udp
└ prefix
```

A complete example in `docker-compose.yml`:

```yaml
services:
  shop:
    image: traefik/whoami
    labels:
      - "traefik.enable=true"                                      # opt in (exposedByDefault=false)
      - "traefik.http.routers.shop.rule=Host(`shop.localhost`)"    # which requests
      - "traefik.http.routers.shop.entrypoints=web"                # on which port
      - "traefik.http.routers.shop.middlewares=strip-api"          # processing on the way
      - "traefik.http.routers.shop.service=shop"                   # where to send them
      - "traefik.http.middlewares.strip-api.stripprefix.prefixes=/api"
      - "traefik.http.services.shop.loadbalancer.server.port=80"   # port inside the container
```

Notes:

- **Quote every label** in YAML. Rules contain backticks, `&&`, `||` and `!`, and YAML treats some of these specially at the start of a value.
- `traefik.enable=true` is not a routing option. It is a flag for the provider: "look at this container".
- A container that defines exactly one service does not need `routers.<name>.service`: its routers use that service automatically. With several services on one container, name the service on every router.
- Lists are comma-separated in labels: `middlewares=strip-api,auth`.
- Label keys are case-insensitive. Most examples write them in lower case.

#### `$$` escaping in Compose

Docker Compose replaces `$NAME` in `docker-compose.yml` with environment variables **before** Traefik sees the labels. A bcrypt hash such as `$2y$10$abc...` is full of `$`: Compose rejects it with an "invalid interpolation format" error (`$2` is not a valid variable name). An Apache MD5 hash (`$apr1$...`) is worse: `$apr1` *is* a valid name, so Compose silently substitutes an empty string and every login fails.

Write each `$` as `$$`. Compose turns `$$` back into a single `$`:

```yaml
- "traefik.http.middlewares.auth.basicauth.users=admin:$$2y$$10$$ObwH..."
```

This applies only to labels in Compose files. In `traefik.yml`, file provider files and `docker run -l '...'` (single-quoted), use single `$`.

### File provider

The file provider reads YAML (or TOML) files. The tree is the same as the labels, written as normal YAML:

```yaml
# dynamic/shop.yml
http:
  routers:
    shop:
      rule: "Host(`shop.localhost`)"
      entryPoints:
        - web
      middlewares:
        - strip-api
      service: shop

  middlewares:
    strip-api:
      stripPrefix:
        prefixes:
          - /api

  services:
    shop:
      loadBalancer:
        servers:
          - url: "http://shop:80"    # with the file provider you list servers yourself
```

Enable it in static config:

```yaml
providers:
  file:
    directory: /etc/traefik/dynamic   # every .yml/.toml in this folder
    watch: true                       # reload on change (default true)
```

Use `filename:` instead of `directory:` for a single file. Prefer `directory` with Docker bind mounts: many editors save a file by replacing it, and a single-file bind mount keeps pointing at the old version, so Traefik never sees your change. A mounted directory does not have that problem.

Some things can **only** be configured with the file provider (or Kubernetes), never with Docker labels:

- TLS certificates, TLS options (`minVersion`, ciphers) and certificate stores
- `serversTransport` settings shared between services
- Services that point to things that are not containers (a VM, an external API)
- Weighted services (canary releases) and mirroring

### Referencing across providers: `@provider`

Every dynamic object belongs to the provider that defined it. Inside one provider you can use the short name. Across providers you need the full name:

```yaml
# label on a Docker container, using a middleware defined in a file
- "traefik.http.routers.shop.middlewares=hsts@file"
```

```yaml
# file provider router, using a service generated from Docker labels
http:
  routers:
    legacy:
      rule: "PathPrefix(`/legacy`)"
      service: shop@docker
```

Without `@file`, Traefik looks for `hsts@docker`, does not find it, and the router fails with an error like `middleware "hsts@docker" does not exist`. The dashboard shows the router in red with that message. The router is then **not served at all**, so requests get `404`.

Built-in objects live under `@internal`: `api@internal` (dashboard and API), `ping@internal`, `prometheus@internal`.

## Rule syntax

### Matchers

Values go in backticks. In v3 each matcher takes **one** value.

| Matcher | Matches | Example |
| --- | --- | --- |
| `Host` | Host header (port ignored) | `` Host(`shop.localhost`) `` |
| `HostRegexp` | Host by Go regex | `` HostRegexp(`^.+\.example\.com$`) `` |
| `Path` | Exact path | `` Path(`/health`) `` |
| `PathPrefix` | Path starts with | `` PathPrefix(`/api`) `` |
| `PathRegexp` | Path by Go regex | `` PathRegexp(`^/users/[0-9]+$`) `` |
| `Method` | HTTP method | `` Method(`POST`) `` |
| `Header` | Header has exact value | `` Header(`X-Canary`, `true`) `` |
| `HeaderRegexp` | Header matches regex | `` HeaderRegexp(`User-Agent`, `curl`) `` |
| `Query` | Query parameter has value | `` Query(`debug`, `1`) `` |
| `QueryRegexp` | Query parameter matches regex | `` QueryRegexp(`page`, `^[0-9]+$`) `` |
| `ClientIP` | Client IP or CIDR | `` ClientIP(`10.0.0.0/8`) `` |

### Operators

| Operator | Meaning | Example |
| --- | --- | --- |
| `&&` | and | `` Host(`a.com`) && PathPrefix(`/api`) `` |
| `\|\|` | or | `` Host(`a.com`) \|\| Host(`www.a.com`) `` |
| `!` | not | `` Host(`a.com`) && !PathPrefix(`/admin`) `` |
| `( )` | grouping | `` Host(`a.com`) && (Path(`/`) \|\| PathPrefix(`/app`)) `` |

**`PathPrefix` is a plain string prefix.** `` PathPrefix(`/api`) `` also matches `/apiary` and `/api-docs`. If that matters, use `` PathPrefix(`/api/`) || Path(`/api`) ``.

### Priority

When several routers match the same request, the one with the highest `priority` wins. If you do not set one, **priority equals the length of the rule string**. So longer (usually more specific) rules win automatically:

| Router | Rule | Default priority |
| --- | --- | --- |
| `site` | `` Host(`localhost`) `` | 17 |
| `api` | `` Host(`localhost`) && PathPrefix(`/api`) `` | 39 |

A request to `localhost/api/users` matches both; `api` wins because 39 > 17. A request to `localhost/about` matches only `site`.

This usually does what you want, but rule length is not specificity. A short regex can be more specific than a long `||` chain. Set the priority explicitly when it matters:

```yaml
- "traefik.http.routers.site.priority=1"         # catch-all: lowest
- "traefik.http.routers.maintenance.priority=1000"  # overrides everything
```

Traefik's own internal routers (for example the HTTP→HTTPS entrypoint redirect) use very high priorities so they always win.

## v2 to v3 differences you will meet online

Many blog posts and answers are written for Traefik v2 (or even v1, which used `frontend`/`backend` and is completely different). The v2→v3 changes that break copy-pasted config most often:

| v2 | v3 |
| --- | --- |
| `` Host(`a.com`, `b.com`) `` | `` Host(`a.com`) \|\| Host(`b.com`) `` |
| `` HostRegexp(`{sub:[a-z]+}.a.com`) `` | `` HostRegexp(`^[a-z]+\.a\.com$`) `` (plain Go regex) |
| `` Headers(`X-A`, `1`) `` / `HeadersRegexp` | `` Header(`X-A`, `1`) `` / `HeaderRegexp` |
| `` Query(`page=2`) `` | `` Query(`page`, `2`) `` |
| `` PathPrefix(`/{id:[0-9]+}`) `` (regex inside) | `` PathRegexp(`^/[0-9]+`) `` |
| `providers.docker.swarmMode=true` | Separate `providers.swarm` provider |

During a migration you can keep the old rule syntax with the static option `core.defaultRuleSyntax=v2`, or per router with `ruleSyntax`. Treat that as temporary; see the [v3 migration guide](https://doc.traefik.io/traefik/migration/v2-to-v3/).

## Validate config

Traefik has no `nginx -t` equivalent for dynamic configuration: providers deliver config continuously, and Traefik validates each piece as it arrives. Your checks are:

```sh
docker compose logs traefik | grep -iE 'error|ERR'     # parse errors, conflicts, missing references
curl -s localhost:8081/api/http/routers | jq           # what Traefik actually built (needs jq)
```

And the dashboard at <http://localhost:8081/dashboard/>: routers with errors are shown in red with the error text.

Static configuration is validated at startup. An unknown flag or option stops Traefik from starting and the log says which one.
