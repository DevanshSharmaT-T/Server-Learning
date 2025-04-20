# Core concepts

## Images and containers

The same as in Docker, and compatible with it: Podman runs **OCI images**, the format Docker builds and Docker Hub serves. An image built with `docker build` runs on Podman and the other way round. A **container** is a process started from an image, with its own file system view, network, process IDs and resource limits.

New to images and containers? The [Docker section](../../docker/docs/02-core-concepts.md) covers the basics; this page covers what is different.

## No daemon: fork and exec

```
 Docker                                     Podman
 ──────                                     ──────
 docker (CLI) ── API ──> dockerd            podman (CLI = the engine)
                          └─ containerd        │ sets up storage, network
                              └─ shim          └─ conmon ── crun ── container
                                  └─ container      (podman exits)
```

`podman run` does all the work itself, then starts **conmon** (container monitor) and exits. conmon starts the OCI runtime (**crun**), which creates the container, and stays as its parent: it collects logs and the exit code. One conmon per container.

Consequences:

| | |
| --- | --- |
| No single point of failure | Upgrading or crashing Podman does not touch running containers |
| No root-owned socket | No `docker` group that is effectively root |
| Fits under systemd | A container is a process tree that systemd can start, watch, limit and log, like any service ([Quadlet](03-quadlet-anatomy.md)) |
| No daemon to restart containers | Nothing restarts containers at boot on its own; systemd does, through Quadlet |
| State on disk | `podman ps` reads `/var/lib/containers/storage` (a SQLite database in Podman 5), not a server |

For tools that need the Docker API, `podman system service` (or `podman.socket`) provides a compatible socket on demand ([Docker to Podman](06-docker-to-podman.md)).

## The building blocks

| Component | Package | Role |
| --- | --- | --- |
| `podman` | `podman` | CLI and engine |
| `conmon` | `conmon` | Monitors one container |
| `crun` (or `runc`) | `crun` | OCI runtime: creates namespaces and cgroups, starts the process |
| containers/storage | (in Podman) | Images and container layers, overlayfs, in `/var/lib/containers/storage` or `~/.local/share/containers/storage` |
| containers/image | (in Podman) | Pulls and pushes; `registries.conf`, `policy.json` |
| `netavark` | `netavark` | Rootful networks: bridges, veth, addresses, firewall |
| `aardvark-dns` | `aardvark-dns` | DNS between containers on a network |
| `pasta` | `passt` | Rootless networking in user space |
| Buildah (library) | (in Podman) | `podman build` |
| Quadlet | `podman` | systemd generator for `.container`, `.volume`, `.network`, `.pod`, `.kube`, `.image`, `.build` files |

Podman, Buildah, Skopeo and CRI-O share these libraries; they read the same configuration.

## Configuration files

| File | Content |
| --- | --- |
| `/etc/containers/registries.conf`, `registries.conf.d/*.conf` | Search registries, short-name aliases, mirrors, insecure registries |
| `/etc/containers/policy.json` | Which images may be pulled; signature checks |
| `/etc/containers/storage.conf` | Storage driver and paths |
| `/etc/containers/containers.conf` | Defaults for every container: log driver, network backend, default capabilities, ... |
| `~/.config/containers/*` | The same files per user, for rootless Podman; they override the system ones |

`podman info` shows the result of all of them.

## Rootful and rootless

| | Rootful (`sudo podman`, root) | Rootless (any user) |
| --- | --- | --- |
| Storage | `/var/lib/containers/storage` | `~/.local/share/containers/storage` |
| Runtime state | `/run/containers`, `/run/libpod` | `$XDG_RUNTIME_DIR/containers`, `$XDG_RUNTIME_DIR/libpod` |
| Container root is | root on the host | the user on the host |
| IDs | host IDs | a **user namespace** from `/etc/subuid`, `/etc/subgid` |
| Networking | netavark bridge + nftables/iptables | pasta (Podman 5 default) or slirp4netns |
| Ports < 1024 | yes | no, unless `net.ipv4.ip_unprivileged_port_start` is lowered |
| Quadlet files | `/etc/containers/systemd/` | `~/.config/containers/systemd/` |

Rootless is the safer default: a container escape lands as an ordinary user. Each user, including root, has their own images and containers; they do not see each other's.

### The user namespace

```
 container uid      host uid
 0              ->  the user (e.g. 1000)
 1 ... 65536    ->  100000 ... 165535    (alice:100000:65536 in /etc/subuid)
```

`podman unshare` enters this namespace without a container, for example to change owners of files the container created. `--userns=keep-id` maps the user to the same uid inside, instead of to 0 ([usecase 02](../usecases/02-rootless/), [Lab 04](../labs/04-rootless-volume-permission/)).

## Image names

Podman supports many registries equally and has **no default registry**. Write image names in full:

```
docker.io/library/nginx:stable-alpine
└──┬────┘ └──┬──┘ └─┬─┘ └────┬─────┘
 registry  namespace name    tag
```

A **short name** (`nginx`) is resolved by an alias in `registries.conf.d/` or by `unqualified-search-registries` in `registries.conf`. Debian defines aliases for some images and no search registries ([Lab 01](../labs/01-short-name/)).

## Networks

| Network | DNS between containers | Created by |
| --- | --- | --- |
| `podman` (default, rootful, 10.88.0.0/16) | **no** | Podman, always there |
| Your networks (`podman network create`, Quadlet `.network`) | yes, by aardvark-dns | you |
| pasta (rootless default) | no; only with a created network | Podman per container |
| `host`, `none` | n/a | — |

Containers that talk to each other belong on a network you created ([usecase 03](../usecases/03-networks-and-volumes/), [Lab 02](../labs/02-no-dns-on-default-network/)).

## Pods

A **pod** is a group of containers sharing a network namespace (and by default IPC and UTS), held by a small **infra** container. Containers in a pod talk over `localhost`; ports are published by the pod. The concept, and the YAML (`podman kube play`), come from Kubernetes ([usecase 04](../usecases/04-pods/)).

## Quadlet

Podman's answer to "who starts containers at boot?" is systemd. A **Quadlet file** (`web.container`) describes a container in a few lines; at boot and at `systemctl daemon-reload`, the Quadlet **generator** turns it into `web.service`. From there it is an ordinary service: `systemctl`, `journalctl`, `Restart=`, dependencies, timers ([usecase 05](../usecases/05-quadlet/), [Quadlet anatomy](03-quadlet-anatomy.md)).

Next: [Quadlet anatomy](03-quadlet-anatomy.md)
