# Install

There are two products with "Docker" in the name, and which one you want depends on your operating system.

| You are on | Install | What you get |
| --- | --- | --- |
| Linux (server or desktop) | **Docker Engine** from Docker's own package repository | The `dockerd` daemon, the `docker` CLI, containerd, Buildx and Compose plugins. Containers run directly on your kernel. |
| macOS or Windows | **Docker Desktop** | A small Linux VM managed for you, plus the same CLI, Buildx, Compose, and a GUI. Containers run inside that VM. |

Containers need a Linux kernel. On macOS and Windows there is no way around a VM; Docker Desktop just hides it well.

## Docker Engine on Linux (official repository)

Use Docker's repository rather than your distribution's package (`docker.io` on Debian/Ubuntu, `podman-docker` on Fedora). Distribution packages are often older and some ship without the Compose v2 plugin.

### Debian / Ubuntu

Remove any older or unofficial packages first (it is fine if none are installed):

```sh
for pkg in docker.io docker-doc docker-compose podman-docker containerd runc; do
  sudo apt-get remove -y $pkg
done
```

Add Docker's signing key and repository. This is the Ubuntu version; on Debian, replace `ubuntu` with `debian` in both URLs (the codename expression works on both):

```sh
sudo apt-get update
sudo apt-get install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] \
https://download.docker.com/linux/ubuntu \
$(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}") stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
```

Install:

```sh
sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
```

| Package | What it is |
| --- | --- |
| `docker-ce` | The daemon, `dockerd` |
| `docker-ce-cli` | The `docker` command you type |
| `containerd.io` | The container runtime the daemon delegates to (see [core concepts](02-core-concepts.md#architecture-client-daemon-containerd-runc)) |
| `docker-buildx-plugin` | BuildKit-based `docker build` / `docker buildx` |
| `docker-compose-plugin` | Compose v2, used as `docker compose` (with a space) |

### Fedora, RHEL, CentOS Stream, others

The steps are the same idea (add the repo, install the same five packages, start the service) but the repo commands differ per distribution and `dnf` version. Follow the page for your distribution at <https://docs.docker.com/engine/install/>.

On these systems the service is not started automatically:

```sh
sudo systemctl enable --now docker
```

### Convenience script (throw-away machines only)

```sh
curl -fsSL https://get.docker.com -o get-docker.sh
sudo sh get-docker.sh
```

Handy for a lab VM. Read the script before running it, and do not use it on servers you care about: it is not meant for upgrades and gives you no say in versions.

## Docker Desktop (macOS, Windows)

Download it from <https://docs.docker.com/desktop/>, install, and start it once. It must be running for `docker` commands to work (look for the whale icon).

- **Windows:** uses the WSL 2 backend. Run the commands in this repo from a WSL 2 shell (Ubuntu, for example) and keep project files inside the WSL filesystem (`~/...`, not `/mnt/c/...`); bind mounts from the Windows side are much slower.
- **macOS:** works on Apple silicon and Intel. On Apple silicon your containers are `linux/arm64` by default. See "exec format error" in [troubleshooting](05-troubleshooting.md#exec-format-error).
- **Resources:** Desktop's VM has a fixed CPU, memory and disk allocation (Settings → Resources). "No space left on device" on Desktop usually means that virtual disk is full, not your Mac's disk.
- **Licensing:** Docker Desktop is free for personal use, education, and small businesses, but larger companies need a paid subscription. Check the current terms on Docker's site before using it at work. Docker Engine on Linux has no such restriction.

## Post-install (Linux)

### Check it works

```sh
sudo docker run hello-world
```

This pulls a tiny image from Docker Hub, runs it, and prints a message that starts with "Hello from Docker!" followed by an explanation of the steps that just happened. Read it once: it is a good summary of client, daemon, registry and container.

### Run `docker` without `sudo` (and what that really means)

By default only root can talk to the daemon through its socket, `/var/run/docker.sock`. To let your user do it, add yourself to the `docker` group:

```sh
sudo groupadd docker          # usually exists already; an error saying so is fine
sudo usermod -aG docker "$USER"
```

Then **log out and back in** (or run `newgrp docker` in the current shell) so the new group takes effect, and try again without `sudo`:

```sh
docker run hello-world
```

> **The `docker` group is root-equivalent.** Anyone in it can run
> `docker run -v /:/host -it alpine:3.20 chroot /host` and get a root shell on the host.
> Only add users you would also give `sudo` to. On shared machines, consider
> [rootless mode](https://docs.docker.com/engine/security/rootless/), where the daemon itself runs as your user.

### Start on boot

Debian and Ubuntu enable the service on install. Elsewhere:

```sh
sudo systemctl enable --now docker.service containerd.service
```

### Compose v2

Compose v2 is a CLI plugin, so the command is `docker compose` (with a space). The old Python tool `docker-compose` (with a dash) is v1 and no longer maintained. Everything in this repo uses v2.

```sh
docker compose version
```

If you get `docker: 'compose' is not a docker command.`, the `docker-compose-plugin` package is missing.

## Check your install

```sh
docker version          # client AND server versions; if the server part errors, the daemon is not reachable
docker info             # storage driver, cgroup version, number of containers/images, registry mirrors
docker compose version
docker buildx version
```

`docker version` is the fastest way to tell "the CLI is installed" apart from "the CLI can talk to the daemon". The second half of its output, `Server:`, only appears when the daemon answers.

## Important paths (Linux, Docker Engine)

| Path | Purpose |
| --- | --- |
| `/var/run/docker.sock` | Unix socket the CLI talks to. Access to it = root on the host. |
| `/var/lib/docker/` | Everything Docker stores: image layers, container filesystems, volumes, build cache. Never edit by hand. |
| `/var/lib/docker/volumes/` | Data of named volumes |
| `/etc/docker/daemon.json` | Daemon configuration (log driver, registry mirrors, default address pools). Restart the daemon after changing it. |
| `~/.docker/config.json` | Your CLI settings and registry credentials from `docker login` |

## Podman: the daemonless alternative

[Podman](https://podman.io/) runs the same OCI images with a CLI modelled on Docker's. The big differences: there is no long-running daemon (each `podman` command starts its containers directly), and it runs **rootless by default**, so a container escape lands as your user, not root.

```sh
alias docker=podman
```

That alias makes most of this repo work unchanged. Gotchas you will hit:

- **Short image names.** `podman pull nginx:stable-alpine` may ask which registry you mean. Use full names (`docker.io/library/nginx:stable-alpine`) or configure `unqualified-search-registries` in `/etc/containers/registries.conf`.
- **Compose.** `podman compose` is a thin wrapper that calls an external provider (`docker-compose` or `podman-compose`), which you install separately. Behavior is close, not identical.
- **Low ports.** Rootless containers cannot publish ports below 1024 by default. This repo uses 8080, so you are fine.
- **SELinux** (Fedora, RHEL): bind mounts may need a `:Z` or `:z` suffix, for example `-v ./html:/usr/share/nginx/html:Z`.
- **Restart policies and start-on-boot** need systemd (Podman generates units for you, see "Quadlet" in its docs) because there is no daemon to restart things.
- **Scripts that talk to `/var/run/docker.sock`** need Podman's API socket enabled (`systemctl --user enable --now podman.socket`) and `DOCKER_HOST` pointed at it.
