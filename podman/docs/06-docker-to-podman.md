# Docker to Podman

What carries over, what changes, and how to move a Docker host.

## The same

- **Images**: OCI format both ways. `Dockerfile`s build with `podman build` unchanged.
- **Most CLI commands and flags**: `run`, `ps`, `logs`, `exec`, `build`, `pull`, `push`, `images`, `volume`, `network`, `inspect`, `-p`, `-v`, `-e`, `--name`, `--restart`.
- **Registries**: Docker Hub, GHCR, Quay, your own. `podman login` writes `$XDG_RUNTIME_DIR/containers/auth.json`, and also reads `~/.docker/config.json`.

```sh
alias docker=podman          # works for most scripts
apt install podman-docker    # a /usr/bin/docker that calls podman (Debian, Fedora)
```

## Different

| Docker | Podman |
| --- | --- |
| `dockerd` daemon, root | No daemon; root or rootless |
| `docker` group = root | No group; each user runs their own containers |
| `docker run nginx` = Docker Hub | Short names need an alias or search registry; write `docker.io/library/nginx` |
| `--restart=always` survives reboot (dockerd restarts it) | Needs systemd: Quadlet, or `podman-restart.service` enabled |
| Default network `bridge` | Default network `podman` (both without DNS) |
| Compose creates a network per project | Quadlet: networks are explicit files |
| `docker compose` (built in) | `podman compose` calls an external provider (`docker-compose` or `podman-compose`) |
| Swarm | None; pods on one host, Kubernetes YAML for more |
| Logs in JSON files by default | Journal by default on systemd systems |
| One image store | One per user |

## Compose files

Three ways, from least to most change:

1. **`podman compose`** with `docker-compose` (the Docker Compose binary) against Podman's Docker-compatible API:

   ```sh
   systemctl enable --now podman.socket                 # /run/podman/podman.sock
   export DOCKER_HOST=unix:///run/podman/podman.sock
   docker-compose up -d                                 # or: podman compose up -d
   ```

   Rootless: `systemctl --user enable --now podman.socket`, socket `$XDG_RUNTIME_DIR/podman/podman.sock`.

2. **`podman-compose`** (a separate Python tool, packaged in Debian 13): reads the file and runs `podman` commands. Covers common files; edge cases differ.

3. **Quadlet**: translate each service into a `.container` file, each named volume into a `.volume`, the default network into one `.network`. More files, but then systemd owns start order, restarts, logs and boot, and there is no Compose process to keep alive. The usual choice for servers.

| `docker-compose.yml` | Quadlet |
| --- | --- |
| `services.web.image` | `web.container`: `Image=` (full name) |
| `ports: ["8080:80"]` | `PublishPort=8080:80` |
| `volumes: ["data:/var/lib/x"]` | `data.volume` + `Volume=data.volume:/var/lib/x` |
| `environment:` / `env_file:` | `Environment=` / `EnvironmentFile=` |
| (implicit project network) | `app.network` + `Network=app.network` in every container |
| `depends_on: [db]` | `[Unit]` `Requires=db.service` + `After=db.service` |
| `restart: always` | `[Service]` `Restart=always` + `[Install]` `WantedBy=` |
| `command:` | `Exec=` |
| `healthcheck:` | `HealthCmd=`, `HealthInterval=`, ... |
| `deploy.resources.limits.memory` | `[Service]` `MemoryMax=` |

[podlet](https://github.com/containers/podlet) generates Quadlet files from `docker run` commands and Compose files: a starting point, then read and adjust.

## Tools that need the Docker socket

CI runners, Traefik's Docker provider, Portainer, Testcontainers and others talk to `/var/run/docker.sock`. Podman's API socket implements the Docker API (version 1.40 compatibility):

```sh
systemctl enable --now podman.socket
ls -l /run/podman/podman.sock
curl -s --unix-socket /run/podman/podman.sock http://d/_ping         # OK
```

Point the tool at it (`DOCKER_HOST=unix:///run/podman/podman.sock`, or mount it as `/var/run/docker.sock`). `podman-docker` also creates a `/var/run/docker.sock` link on some distributions. Socket activation starts `podman system service` only while clients are connected.

Mounting the rootful socket into a container gives it root on the host, exactly like Docker's socket. Prefer a rootless user's socket where the tool allows it.

## Moving a host

```sh
# on the Docker host
docker save -o images.tar img1:tag img2:tag
docker run --rm -v data:/d -v "$PWD":/b alpine tar -C /d -cf /b/data.tar .

# on the Podman host
podman load -i images.tar
podman volume create systemd-data
podman volume import systemd-data data.tar
```

Then write the Quadlet files, `daemon-reload`, start, and compare `podman ps` with the old `docker ps`.

## Checklist

- [ ] Every image name fully qualified
- [ ] A network for services that talk to each other
- [ ] Ports below 1024 only for rootful containers (or a sysctl)
- [ ] Rootless users: `/etc/subuid`, `/etc/subgid`, lingering
- [ ] `[Install]` `WantedBy=` in every Quadlet file that must start at boot
- [ ] `TimeoutStartSec=` for big images
- [ ] Logs: `journalctl -u`, not `/var/lib/docker/containers/*/*.log`
- [ ] Tools that used `docker.sock` pointed at `podman.sock`

Back to the [learning path](../README.md#learning-path)
