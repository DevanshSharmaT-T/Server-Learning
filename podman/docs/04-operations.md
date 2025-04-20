# Operations

Day-to-day work on a Podman server. Commands are for root; for rootless services, the same as the user, with `systemctl --user`.

## Deploy or change a service

```sh
vi /etc/containers/systemd/web.container
/usr/libexec/podman/quadlet -dryrun > /dev/null    # errors only
systemctl daemon-reload
systemctl restart web
systemctl status web
journalctl -u web -n 20
```

A new image tag in `Image=` takes effect at the restart. Pull first (`podman pull <image>`) to keep the downtime to a few seconds.

## Inspect

```sh
podman ps                              # running containers
podman ps -a --format '{{.Names}}\t{{.Status}}\t{{.Image}}'
podman ps --format '{{.Names}} {{.Labels.PODMAN_SYSTEMD_UNIT}}'   # which unit runs which container
podman inspect web | less
podman top web
podman stats --no-stream
podman port web
podman events --since 1h --filter container=web
```

## Logs

Quadlet containers log to the **journal** (Podman's default log driver on systemd systems):

```sh
journalctl -u web -f
journalctl -u web --since '10 min ago' -p warning
podman logs --tail 50 web              # the same lines, read through Podman
```

Containers started by hand without systemd also log to the journal, tagged with the container name: `journalctl CONTAINER_NAME=web`.

## Images

```sh
podman images
podman pull docker.io/library/nginx:stable-alpine
podman image inspect docker.io/library/nginx:stable-alpine --format '{{.Digest}}'
podman image prune                     # dangling images
podman image prune -a                  # every image no container uses
podman system df
```

Pin tags you deploy (`nginx:1.28-alpine`, or a digest `@sha256:...`) when you need to know exactly what runs; use moving tags (`stable-alpine`) together with `podman auto-update` when you want updates.

## Updates

```sh
podman auto-update --dry-run           # what would change
podman auto-update                     # pull/compare, restart units, roll back on failure
systemctl enable --now podman-auto-update.timer      # daily
```

Only containers with `AutoUpdate=` started by systemd units are considered ([usecase 07](../usecases/07-auto-update/)).

## Volumes and backups

```sh
podman volume ls
podman volume inspect systemd-site --format '{{.Mountpoint}}'
systemctl stop web
podman volume export systemd-site > /backup/site-$(date +%F).tar
systemctl start web
podman volume import systemd-site /backup/site-2025-04-14.tar
```

Stop the writing service before a backup of a database volume, or use the database's own dump tool (`podman exec db pg_dump ...`).

## Resource limits

In the `[Service]` section of the Quadlet file (systemd applies them to the whole cgroup) or in `[Container]` with `PodmanArgs=--memory 512m`:

```ini
[Service]
MemoryMax=512M
CPUQuota=50%
TasksMax=200
```

```sh
systemctl show web -p MemoryCurrent -p CPUUsageNSec
systemd-cgtop
```

## Clean up

```sh
podman container prune                 # stopped containers
podman system prune                    # stopped containers, unused networks, dangling images, build cache
podman system prune -a --volumes       # everything not in use. Read the prompt.
```

## Upgrading Podman

`apt upgrade podman` replaces the binaries. Running containers keep running (no daemon to restart). Restart the Quadlet services when convenient to pick up the new version for them; check the release notes for storage or network migrations. `podman system migrate` restarts the rootless pause process after changes to `/etc/subuid`.

## Health checks

```ini
[Container]
HealthCmd=wget -q -O /dev/null http://127.0.0.1/
HealthInterval=30s
HealthRetries=3
HealthOnFailure=kill
```

```sh
podman ps                               # (healthy) / (unhealthy) in STATUS
podman healthcheck run web              # run it now; exit code 0 = healthy
```

Health checks run from systemd timers that Podman creates (`systemctl list-timers | grep <container id>`). `HealthOnFailure=kill` lets `Restart=` replace a hanging container.

Next: [Usecase 06 — Rootless Quadlet](../usecases/06-rootless-quadlet/)
