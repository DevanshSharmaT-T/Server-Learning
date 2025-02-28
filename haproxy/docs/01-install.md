# Install

## Docker (used in this repo)

```sh
docker pull haproxy:lts-alpine
```

| Tag | Meaning |
| --- | --- |
| `haproxy:lts` | Newest long-term-support branch, Debian base |
| `haproxy:lts-alpine` | Newest LTS branch, Alpine base (small image, used here) |
| `haproxy:latest` | Newest stable release, which may be a short-lived non-LTS branch |
| `haproxy:3.2-alpine` | A pinned branch. Use a pinned tag like this in production. |

HAProxy publishes a new LTS branch roughly every year and supports it for five years. The `lts` tag moves to the new branch when it is released, so pin a specific branch (`3.2-alpine`, for example) for anything you deploy.

Every usecase mounts its own `haproxy.cfg` into the container, so you never edit files inside the image.

### Things that are different about the official image

| Fact | Consequence |
| --- | --- |
| There is **no default config** in the image | `docker run haproxy:lts-alpine` alone exits with an error. You always mount a config. |
| Config path is `/usr/local/etc/haproxy/haproxy.cfg` | Mount your file there. |
| Since 2.4 the image runs as the unprivileged user `haproxy`, not root | Binding a port below 1024 inside the container (`bind :80`) can fail with `Permission denied`, depending on your container runtime. This repo always binds `8080`, `8443` and `8404` inside the container to avoid the problem. If you must bind 80, run the container with `--sysctl net.ipv4.ip_unprivileged_port_start=0`. |
| It also cannot write to most directories | Put the Runtime API socket and any state files under `/var/lib/haproxy`, which the `haproxy` user owns. |
| The entrypoint runs `haproxy -W -db -f ...` | `-W` is master-worker mode (needed for clean reloads), `-db` keeps it in the foreground so Docker can supervise it. |
| `STOPSIGNAL` is `SIGUSR1` | `docker stop` triggers a graceful "soft stop": HAProxy stops accepting new connections and finishes current ones. |

## Native install (for reference)

### Debian / Ubuntu

```sh
sudo apt update
sudo apt install haproxy
sudo systemctl enable --now haproxy
```

Distribution packages can be several branches behind. For a current LTS on Debian or Ubuntu, use the packages from <https://haproxy.debian.net/>, which give you the exact `apt` lines for your release.

### RHEL / Fedora

```sh
sudo dnf install haproxy
sudo systemctl enable --now haproxy
```

On RHEL with SELinux enforcing, HAProxy may be blocked from connecting to backend ports that SELinux does not know about. `sudo setsebool -P haproxy_connect_any 1` allows it.

### macOS

```sh
brew install haproxy
haproxy -f /path/to/haproxy.cfg
```

## Check it works

```sh
haproxy -v                         # version
haproxy -vv                        # version + build options (OpenSSL, Lua, Prometheus exporter...)
haproxy -c -f /etc/haproxy/haproxy.cfg   # check a config file without starting
```

In Docker:

```sh
docker run --rm haproxy:lts-alpine haproxy -v
docker run --rm haproxy:lts-alpine haproxy -vv | grep -i -E 'openssl|prometheus'
```

## Important paths

| Path | Purpose |
| --- | --- |
| `/usr/local/etc/haproxy/haproxy.cfg` | Config file in the Docker image |
| `/etc/haproxy/haproxy.cfg` | Config file on native installs |
| `/etc/haproxy/errors/` | Native installs: default error pages (`503.http`, ...) |
| `/var/lib/haproxy/` | Writable state dir: Runtime API socket, server state files. Also the default `chroot` on native installs. |
| `/run/haproxy/admin.sock` | Debian/Ubuntu default Runtime API socket |
| `/var/log/haproxy.log` | Debian/Ubuntu: logs, written by rsyslog |

HAProxy does not write log files itself. It sends log lines to a syslog server, or (since 2.0) straight to stdout. In Docker, this repo uses `log stdout format raw local0`, so you read logs with `docker compose logs`. See [operations](04-operations.md#logs).
