# Podman

> A daemonless container engine, compatible with Docker's images and CLI, that runs containers as ordinary users and hands them to systemd as services.

## What is it?

**Podman** runs OCI containers, the same images Docker runs, with almost the same commands: `podman run`, `podman ps`, `podman build`. The difference is underneath:

- **No daemon.** `podman` does its work and exits; each container is watched by its own small `conmon` process. Nothing central can crash, and there is no root-owned socket.
- **Rootless first.** Any user can run containers. Container root is that user on the host, thanks to a user namespace.
- **systemd-native.** With **Quadlet**, a 10-line `.container` file becomes a systemd service: started at boot, restarted on failure, logged in the journal, updated by `podman auto-update`.
- **Pods.** Groups of containers sharing `localhost`, and `podman kube play` for Kubernetes YAML.

Podman is developed by Red Hat and the containers community, is the default container tool on RHEL, Fedora and their rebuilds, and is packaged by Debian and Ubuntu.

This section uses `debian:13` with the distribution's Podman 5.4.

## Why learn it?

- **Run containers on servers without Docker's daemon**: the standard on RHEL-family servers, and a choice on any distribution
- **Quadlet** is the cleanest way to run a handful of containers on one host: plain systemd units, no Compose process, no orchestrator ([usecase 05](usecases/05-quadlet/))
- **Rootless containers** for per-application users: a container escape is an ordinary user, not root ([usecase 02](usecases/02-rootless/), [usecase 06](usecases/06-rootless-quadlet/))
- **Automatic updates with rollback** without a CI agent on the server ([usecase 07](usecases/07-auto-update/))
- What you know from Docker carries over; the [labs](#labs) are the places where it does not

## When NOT to use it

- **Many hosts, scheduling, self-healing across machines**: that is Kubernetes (or Nomad). Podman is one host at a time.
- **A team deeply invested in Docker Compose and Docker-specific tooling** (Swarm, Docker Desktop extensions, BuildKit-only features): moving buys little; Podman's compatibility is good, not perfect.
- **Windows containers**: Podman runs Linux containers only.
- **Developer laptops on macOS/Windows**: Podman Desktop works, but containers run in a VM either way; pick what the team uses.

New to containers? Start with [docker/](../docker/). Quadlet builds on [systemd/](../systemd/).

## How this section runs

Every setup builds one Debian image with **systemd as PID 1 and Podman installed**, and starts it as a container named `box`, the "server". The containers you run with Podman live **inside** the box. It needs `privileged: true`, and Podman's storage is on Docker volumes. See [Install](docs/01-install.md) for why and for the risks.

```sh
cd usecases/05-quadlet
docker compose up -d --build
docker compose exec box bash                # root on the server
docker compose exec -u alice box bash       # alice, for rootless Podman
```

`privileged: true` gives the container root-level access to your host. Use these setups only on a machine you control, and never expose them.

## 5-minute quick start

```sh
docker compose -f usecases/05-quadlet/docker-compose.yml up -d --build
docker compose -f usecases/05-quadlet/docker-compose.yml exec box bash
```

Inside:

```sh
systemctl status web                        # first boot pulls images: give it a minute
cat /etc/containers/systemd/web.container   # the Quadlet file
systemctl cat web                           # the service Quadlet generated from it
podman ps
curl -s http://127.0.0.1:8080/
journalctl -u web -n 5
```

## Learning path

| Step | Read / run | Level |
| --- | --- | --- |
| 1 | [Install](docs/01-install.md) | 🟢 |
| 2 | [Core concepts](docs/02-core-concepts.md) | 🟢 |
| 3 | [Usecase 01 — Your first container](usecases/01-first-container/) | 🟢 |
| 4 | [Lab 01 — Short name not resolved](labs/01-short-name/) | 🟢 |
| 5 | [Usecase 02 — Rootless containers](usecases/02-rootless/) | 🟡 |
| 6 | [Usecase 03 — Networks and volumes](usecases/03-networks-and-volumes/) | 🟢 |
| 7 | [Usecase 04 — Pods and Kubernetes YAML](usecases/04-pods/) | 🟡 |
| 8 | [Quadlet anatomy](docs/03-quadlet-anatomy.md) | 🟡 |
| 9 | [Usecase 05 — Quadlet: containers as systemd services](usecases/05-quadlet/) | 🟡 |
| 10 | [Lab 02 — No DNS on the default network](labs/02-no-dns-on-default-network/) | 🟡 |
| 11 | [Lab 03 — Quadlet unit not generated](labs/03-quadlet-not-generated/) | 🟡 |
| 12 | [Operations](docs/04-operations.md) | 🟡 |
| 13 | [Usecase 06 — Rootless Quadlet and lingering](usecases/06-rootless-quadlet/) | 🔴 |
| 14 | [Lab 04 — Rootless volume: permission denied](labs/04-rootless-volume-permission/) | 🔴 |
| 15 | [Lab 05 — Rootless service not started at boot](labs/05-rootless-service-not-at-boot/) | 🔴 |
| 16 | [Usecase 07 — Build an image and auto-update](usecases/07-auto-update/) | 🔴 |
| 17 | [Troubleshooting](docs/05-troubleshooting.md) | 🔴 |
| 18 | [Docker to Podman](docs/06-docker-to-podman.md) | 🔴 |

## Usecases

| # | Usecase | Level |
| --- | --- | --- |
| 01 | [Your first container](usecases/01-first-container/) | 🟢 |
| 02 | [Rootless containers](usecases/02-rootless/) | 🟡 |
| 03 | [Networks and volumes](usecases/03-networks-and-volumes/) | 🟢 |
| 04 | [Pods and Kubernetes YAML](usecases/04-pods/) | 🟡 |
| 05 | [Quadlet: containers as systemd services](usecases/05-quadlet/) | 🟡 |
| 06 | [Rootless Quadlet and lingering](usecases/06-rootless-quadlet/) | 🔴 |
| 07 | [Build an image and auto-update](usecases/07-auto-update/) | 🔴 |

Planned: `podman.socket` and the Docker API, a private registry with `AutoUpdate=registry`, `.kube` and `.pod` Quadlet files, secrets (`podman secret`, `Secret=`), resource limits and health checks with `Notify=healthy`, `podman-compose`.

## Labs

| # | Lab | Level |
| --- | --- | --- |
| 01 | [Short name not resolved](labs/01-short-name/) | 🟢 |
| 02 | [No DNS on the default network](labs/02-no-dns-on-default-network/) | 🟡 |
| 03 | [Quadlet unit not generated](labs/03-quadlet-not-generated/) | 🟡 |
| 04 | [Rootless volume: permission denied](labs/04-rootless-volume-permission/) | 🔴 |
| 05 | [Rootless service not started at boot](labs/05-rootless-service-not-at-boot/) | 🔴 |

Nothing here publishes a port, so several setups can run side by side. Every image built in this section is named `learn-podman/...`:

```sh
docker images --filter reference='learn-podman/*'
docker image rm $(docker images -q --filter reference='learn-podman/*')
```

Each setup keeps Podman's images in two volumes (root's and alice's). `docker compose down -v` removes them.

See also: [cheatsheet](cheatsheet.md) · [resources](resources.md)
