# Server Tools — Learn by Running

A hands-on learning repo for the tools that run real servers: web servers, proxies, databases, caches, monitoring, and more.

Every tool has the same shape: read the docs, run the usecases, break things in the labs.

## Who this is for

| Level | You are... | Start with |
| --- | --- | --- |
| 🟢 Beginner | New to servers. Comfortable with a terminal. | Tool `README.md`, then `docs/` in order |
| 🟡 Intermediate | Deployed something before, want to understand it | `usecases/` tagged 🟡, then `labs/` |
| 🔴 Advanced | Work with these tools daily | `usecases/` tagged 🔴, `cheatsheet.md`, `docs/05-troubleshooting.md` |

## Prerequisites

- [Docker](https://docs.docker.com/get-docker/) with Docker Compose v2 (`docker compose version`)
- `curl`
- Basic shell knowledge (`cd`, `ls`, editing a file)

New to Docker? Start with [docker/](docker/).

Nothing is installed on your host. Every usecase and lab runs in containers.

## Tools

| Tool | Category | Status |
| --- | --- | --- |
| [Docker](docker/) | Containers / images / Compose (foundation for every other section) | 🚧 5 usecases, 4 labs |
| [Nginx](nginx/) | Web server / reverse proxy | 🚧 4 usecases, 3 labs |
| [Caddy](caddy/) | Web server / reverse proxy (automatic HTTPS) | 🚧 4 usecases, 3 labs |
| [HAProxy](haproxy/) | Load balancer / reverse proxy | 🚧 4 usecases, 3 labs |
| [Traefik](traefik/) | Reverse proxy / load balancer (Docker-native) | 🚧 4 usecases, 3 labs |
| [Redis](redis/) | In-memory data store / cache / message broker | 🚧 7 usecases, 5 labs |
| [Jenkins](jenkins/) | CI/CD automation server | 🚧 7 usecases, 5 labs |
| [systemd](systemd/) | Init system / service manager | 🚧 7 usecases, 5 labs |
| [Certbot and TLS](certbot/) | Certificates, OpenSSL, ACME / Let's Encrypt | 🚧 6 usecases, 5 labs |
| [Podman](podman/) | Daemonless, rootless containers / Quadlet (systemd) | 🚧 7 usecases, 5 labs |

Planned: PostgreSQL, Prometheus + Grafana, fail2ban/ufw.

## Layout of every tool

```
<tool>/
  README.md          what it is, why, when (and when not), 5-minute quick start
  docs/              concepts, in reading order
  usecases/          runnable configurations, one folder each
    NN-<name>/
      README.md      goal, diagram, steps, verify, gotchas
      docker-compose.yml
      <config files>
      verify.sh      automated pass/fail check
  labs/              broken setups for you to fix
  cheatsheet.md      commands and snippets
  resources.md       official docs and further reading
```

## How to use a usecase

```sh
cd nginx/usecases/01-static-site
docker compose up -d
./verify.sh
docker compose down
```

## How to use a lab

```sh
cd nginx/labs/01-<name>
docker compose up -d     # something is broken
# read README.md, find the bug, fix it
./verify.sh              # passes when fixed
```

Stuck? Each lab has a `SOLUTION.md`. Try first.

## Contributing a new tool

1. Branch from `master`, named after the tool: `git switch -c redis`
2. Copy the template: `cp -r _template redis`
3. Fill it in. Every usecase must run with `docker compose up` and pass `verify.sh`.
4. Add the tool to the table above.
5. Merge into `master`.
