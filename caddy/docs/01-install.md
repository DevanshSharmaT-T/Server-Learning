# Install

## Docker (used in this repo)

```sh
docker pull caddy:2-alpine
```

| Tag | Meaning |
| --- | --- |
| `caddy:2` | Latest Caddy 2.x release |
| `caddy:2-alpine` | Same, Alpine base (small image, used here) |
| `caddy:2.x.y-alpine` | A pinned exact version. Use this in production. |
| `caddy:2-builder` | Image with `xcaddy`, for compiling Caddy with extra plugins |

The image runs `caddy run --config /etc/caddy/Caddyfile --adapter caddyfile`. Every usecase mounts its own Caddyfile at that path, so you never edit files inside the image.

The image also declares two directories you should always keep in volumes: `/data` (certificates, private keys, the local CA) and `/config` (the last active config). See [operations](04-operations.md#data-and-config-directories).

## Native install (for reference)

### Debian / Ubuntu

Caddy is not in the default Debian/Ubuntu repositories at a current version. The project hosts its own apt repository:

```sh
sudo apt install -y debian-keyring debian-archive-keyring apt-transport-https curl
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | sudo gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | sudo tee /etc/apt/sources.list.d/caddy-stable.list
sudo apt update
sudo apt install caddy
```

The package creates a `caddy` user, a systemd service, and starts it. The commands above may change; check the [install page](https://caddyserver.com/docs/install) for the current version.

### RHEL / Fedora

```sh
sudo dnf install 'dnf-command(copr)'
sudo dnf copr enable @caddy/caddy
sudo dnf install caddy
sudo systemctl enable --now caddy
```

### macOS

```sh
brew install caddy
```

### Plain binary

Caddy is one static binary. You can download it from <https://caddyserver.com/download> (which can also add plugins for you) or from the GitHub releases page, put it in your `PATH`, and run it. You then write your own systemd unit; the docs have a ready-made one.

## Check it works

```sh
caddy version          # version
caddy list-modules     # every module compiled into this binary
caddy build-info       # Go version and module versions
curl -I http://localhost   # native package: should return 200 from the default page
```

In Docker:

```sh
docker run --rm caddy:2-alpine caddy version
```

## Plugins and custom builds

Caddy has no runtime plugin loading. Plugins (DNS providers for wildcard certificates, rate limiting, and so on) are Go modules **compiled into** the binary with `xcaddy`. In Docker, the usual pattern is a two-stage build:

```dockerfile
FROM caddy:2-builder AS builder
RUN xcaddy build --with github.com/caddy-dns/cloudflare

FROM caddy:2-alpine
COPY --from=builder /usr/bin/caddy /usr/bin/caddy
```

This repo only uses the standard modules.

## Important paths

| Path | Docker image | Native package (Debian/Fedora) |
| --- | --- | --- |
| Caddyfile | `/etc/caddy/Caddyfile` | `/etc/caddy/Caddyfile` |
| Default web root | `/usr/share/caddy` | `/usr/share/caddy` |
| Data dir (certs, keys, local CA) | `/data/caddy` | `/var/lib/caddy/.local/share/caddy` |
| Config dir (autosaved config) | `/config/caddy` | `/var/lib/caddy/.config/caddy` |
| Logs | stdout/stderr (`docker compose logs`) | journald (`journalctl -u caddy`) |

Caddy picks the data and config directories from the XDG environment variables (`XDG_DATA_HOME`, `XDG_CONFIG_HOME`) or the user's home directory. The Docker image sets them to `/data` and `/config`. Run `caddy environ` to see what a given installation uses.
