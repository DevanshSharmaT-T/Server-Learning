# Install

## Docker (used in this repo)

```sh
docker pull traefik:v3.6
```

| Tag | Meaning |
| --- | --- |
| `traefik:v3.6` | Latest patch release of the 3.6 line (used here) |
| `traefik:v3.6.x` | One exact release, e.g. `v3.6.2`. Best for production. |
| `traefik:v3` | Latest 3.x release: minor upgrades happen without you deciding |
| `traefik:latest` | Whatever is newest, possibly a future major version. Avoid. |

This repo pins `v3.6`. Newer 3.x minors may exist by the time you read this: check the [releases page](https://github.com/traefik/traefik/releases) and the migration notes in the [documentation](https://doc.traefik.io/traefik/) before bumping. Everything here uses Traefik **v3** syntax; v1 and v2 examples you find online often do not work unchanged (see [config anatomy](03-config-anatomy.md#v2-to-v3-differences-you-will-meet-online)).

**Why not an older 3.x?** Docker Engine 29 stopped accepting very old Docker API versions. Traefik releases before v3.6.1 could fail to talk to such an engine at all, so the Docker provider finds nothing. If you must run an older Traefik, check its release notes for Docker API compatibility first.

The official image is Alpine-based, so `sh` and BusyBox `wget` are available inside it. This repo uses that to test backends from inside the Traefik container.

Every usecase passes configuration as command-line flags or mounts a `traefik.yml` into the container, so you never edit files inside the image.

## Native install (for reference)

Traefik is a single static binary. There is no official `apt` or `dnf` package.

### Linux / macOS: binary from GitHub

1. Download the archive for your OS and CPU from the [releases page](https://github.com/traefik/traefik/releases).
2. Extract it and move the binary into your `PATH`:

```sh
tar -xzf traefik_v3.6.*_linux_amd64.tar.gz traefik
sudo mv traefik /usr/local/bin/
traefik version
```

Run it as a systemd service in production. Give it its own unprivileged user, and grant only the capability to bind ports below 1024 (`AmbientCapabilities=CAP_NET_BIND_SERVICE` in the unit file) instead of running it as root.

### macOS: Homebrew

```sh
brew install traefik
```

### Kubernetes

Use the official Helm chart:

```sh
helm repo add traefik https://traefik.github.io/charts
helm install traefik traefik/traefik
```

Kubernetes is out of scope for this repo, but the concepts (entrypoints, routers, services, middlewares) are the same. Only the provider changes.

## Check it works

```sh
traefik version                          # native
docker run --rm traefik:v3.6 version     # Docker
```

Output looks like this (values differ):

```
Version:      3.6.x
Codename:     ...
Go version:   go1.x
Built:        ...
OS/Arch:      linux/amd64
```

## Important paths

| Path | Purpose |
| --- | --- |
| `/etc/traefik/traefik.yml` | Static config file. Traefik looks here first (also `traefik.yaml` / `traefik.toml`). |
| `$HOME/.config/traefik.yml`, `./traefik.yml` | Other places Traefik searches for the static config file |
| `--configFile=/path/to/file.yml` | Use a static config file from anywhere else |
| `/var/run/docker.sock` | Docker socket. Mounted read-only into the container for the Docker provider. |
| `acme.json` (path you choose) | Let's Encrypt certificates and account key. Must be `chmod 600`. |

There is no default path for dynamic configuration: you point the file provider at a file or folder yourself (see [config anatomy](03-config-anatomy.md#file-provider)).

Logs go to stdout by default. Read them with `docker compose logs traefik`.
