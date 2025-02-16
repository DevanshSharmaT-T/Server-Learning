# Install

## Docker (used in this repo)

```sh
docker pull nginx:stable-alpine
```

| Tag | Meaning |
| --- | --- |
| `nginx:stable` | Stable branch, Debian base |
| `nginx:stable-alpine` | Stable branch, Alpine base (small image, used here) |
| `nginx:mainline` | Newest features, still production quality |

Every usecase mounts its own config into the container, so you never edit files inside the image.

## Native install (for reference)

### Debian / Ubuntu

```sh
sudo apt update
sudo apt install nginx
sudo systemctl enable --now nginx
```

### RHEL / Fedora

```sh
sudo dnf install nginx
sudo systemctl enable --now nginx
```

### macOS

```sh
brew install nginx
brew services start nginx
```

Homebrew's Nginx listens on port `8080`, not `80`.

## Check it works

```sh
nginx -v                  # version
nginx -V                  # version + compile options and modules
curl -I http://localhost  # should return HTTP/1.1 200 OK
```

In Docker:

```sh
docker run --rm nginx:stable-alpine nginx -v
```

## Important paths

Paths differ slightly by distro. These are the Docker image / Debian defaults.

| Path | Purpose |
| --- | --- |
| `/etc/nginx/nginx.conf` | Main config file |
| `/etc/nginx/conf.d/*.conf` | Extra configs, included by `nginx.conf` (this repo uses `default.conf` here) |
| `/etc/nginx/sites-available/` + `sites-enabled/` | Debian/Ubuntu native only: one file per site, enabled by symlink |
| `/usr/share/nginx/html/` | Default web root in the Docker image |
| `/var/www/html/` | Default web root on Debian/Ubuntu native install |
| `/var/log/nginx/access.log` | One line per request |
| `/var/log/nginx/error.log` | Errors and warnings |

In the Docker image, `access.log` and `error.log` are symlinks to stdout and stderr. Read them with `docker compose logs`.
