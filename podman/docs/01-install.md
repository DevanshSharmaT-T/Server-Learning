# Install

On a real server Podman is one package, from the distribution:

```sh
apt install podman            # Debian 13: Podman 5.4; Ubuntu 24.04: 4.9
dnf install podman            # Fedora, RHEL 9 and rebuilds (often preinstalled)
podman version
podman info
```

No service to enable, no group to join: Podman has no daemon. Root can run containers immediately; for rootless use, the user needs entries in `/etc/subuid` and `/etc/subgid` ([usecase 02](../usecases/02-rootless/)).

This section needs more: systemd for Quadlet, a user with lingering, and a way to run it all without touching your machine.

## Option 1: Podman inside a container with systemd (used here)

Every usecase and lab builds a Debian 13 image that starts systemd as PID 1, like the [systemd section](../../systemd/docs/01-install.md), with Podman installed. Containers run **inside** that container. Every `Dockerfile` starts the same way:

```Dockerfile
FROM debian:13

ENV container=docker
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      systemd systemd-sysv dbus dbus-user-session libpam-systemd procps \
      podman crun catatonit aardvark-dns nftables passt uidmap \
      ca-certificates curl \
 && rm -rf /var/lib/apt/lists/*

RUN systemctl mask getty.target console-getty.service systemd-udevd.service ...

RUN useradd --create-home --uid 1000 --shell /bin/bash alice \
 && ... alice:100000:65536 >> /etc/subuid, /etc/subgid \
 && mkdir -p /home/alice/.local/share/containers ... \
 && touch /var/lib/systemd/linger/alice \
 && echo 'export XDG_RUNTIME_DIR=/run/user/1000' >> /home/alice/.bashrc

STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
```

| Package | Why |
| --- | --- |
| `systemd`, `systemd-sysv`, `dbus` | systemd as PID 1 ([systemd install](../../systemd/docs/01-install.md)) |
| `dbus-user-session`, `libpam-systemd` | A D-Bus and a session per user: rootless Podman and `systemctl --user` need them |
| `podman` | Pulls in `conmon`, `netavark`, `golang-github-containers-common` (the config files in `/etc/containers`) |
| `crun` | The OCI runtime that creates the containers |
| `catatonit` | The tiny init for pod infra containers and `--init` |
| `aardvark-dns` | DNS between containers on user-created networks |
| `nftables` | netavark on Debian writes its firewall rules with `nft` |
| `passt` | `pasta`, the network for rootless containers |
| `uidmap` | `newuidmap` / `newgidmap`, setuid helpers for rootless user namespaces |

`--no-install-recommends` keeps the image small, so everything Podman only *recommends* is listed by hand. A normal `apt install podman` installs these automatically.

| alice line | Why |
| --- | --- |
| `useradd --uid 1000` | An ordinary user for the rootless usecases |
| `/etc/subuid`, `/etc/subgid` | 65536 subordinate IDs for her user namespace |
| `/home/alice/.local/share/containers` | Created and owned by her before Docker mounts a volume there |
| `/var/lib/systemd/linger/alice` | What `loginctl enable-linger alice` creates: her user manager starts at boot |
| `XDG_RUNTIME_DIR` in `.bashrc` | `docker compose exec -u alice` is not a login, so nothing else sets it |

And every `docker-compose.yml`:

```yaml
services:
  box:
    build: .
    privileged: true
    cgroup: private
    tmpfs: [/run, /run/lock, /tmp]
    sysctls:
      net.ipv4.ip_unprivileged_port_start: 1024
    volumes:
      - containers:/var/lib/containers
      - alice-containers:/home/alice/.local/share/containers
```

| Key | Why |
| --- | --- |
| `privileged: true` | systemd needs a writable cgroup tree; Podman needs to create namespaces, mounts, network devices and nftables rules |
| `cgroup: private`, `tmpfs` | For systemd, as in the systemd section |
| `sysctls` | Docker sets `ip_unprivileged_port_start` to 0 in its containers. 1024 is the Linux default, so rootless port limits behave as on a real server |
| `volumes` | Podman's storage uses overlayfs. The box's own root file system is already Docker's overlayfs, and overlay on overlay is usually refused by the kernel. A volume is a plain directory on the host |

### The risk

Same as in the systemd section, plus more: a privileged container that itself creates containers and firewall rules. It sees all host devices and the host's kernel log. Use it only on a machine you control, with the files from this repository, and never publish its ports. `docker compose down -v` removes everything, including pulled images.

### Requirements

- Docker with **cgroup v2** (`docker info | grep -i cgroup` shows `Cgroup Version: 2`).
- A host kernel with nftables (any current distribution) and overlayfs. The host's file system for Docker volumes must support overlay as an upper layer (ext4 and xfs do).
- Network access to Docker Hub: the boxes pull `docker.io/library/nginx:stable-alpine` and `docker.io/library/alpine:3.21`. Each setup has its own storage volume and pulls them once.
- Docker Desktop for macOS and Windows works the same way, inside its Linux VM.

## Option 2: a virtual machine

The most realistic setup. A Debian 13 or Fedora VM, then `apt install podman` / `dnf install podman`:

```sh
multipass launch --name podman-lab 24.04 && multipass shell podman-lab     # Ubuntu: Podman 4.9, older Quadlet
vagrant init debian/trixie64 && vagrant up && vagrant ssh                  # if the box name exists for your provider
```

Copy a usecase's `quadlet/` files to `/etc/containers/systemd/` (or `~/.config/containers/systemd/`), then follow the README from `systemctl daemon-reload` on. `verify.sh` drives Docker and will not work there.

## Option 3: your own Linux machine

Podman installs next to Docker without conflict; they do not share images or containers. Rootless Podman on your desktop is low-risk: everything lives in `~/.local/share/containers`. Quadlet files in `~/.config/containers/systemd/` start with your user manager; remove them and `systemctl --user daemon-reload` when you are done.

## Podman Desktop and `podman machine`

On macOS and Windows, Podman runs Linux containers in a VM managed by `podman machine` (or the GUI, Podman Desktop). Fine for development; systemd and Quadlet happen inside that VM, so this section's Option 1 or 2 is closer to a server.

## Check that it works

```sh
docker compose exec box podman info --format '{{.Host.OCIRuntime.Name}} {{.Store.GraphDriverName}} {{.Host.NetworkBackend}}'
# crun overlay netavark
docker compose exec box systemctl is-system-running        # running (or degraded)
```

| Symptom | Cause |
| --- | --- |
| Storage errors mentioning overlay at the first pull | `/var/lib/containers` is not a volume; check `docker-compose.yml` |
| `Failed to connect to bus` | systemd is not PID 1; check `privileged` and `CMD` |
| netavark errors about nftables when a container starts | `nftables` missing in the image |
| `newuidmap` errors, or `there might not be enough IDs available in the namespace` | No subordinate IDs for the user, or `uidmap` missing |

Next: [Core concepts](02-core-concepts.md)
