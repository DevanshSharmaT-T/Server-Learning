# Install

## How this section runs

Nothing is installed on your host. Every usecase and lab builds the same Debian 13 image:

```dockerfile
FROM debian:13
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl openssl nginx certbot python3-certbot-nginx procps \
 ...
```

| Package | What for |
| --- | --- |
| `openssl` | Keys, certificates, a local CA, `s_client` for testing |
| `nginx` | The web server that serves the certificates |
| `certbot` | The ACME client (Debian 13 ships Certbot 4.0) |
| `python3-certbot-nginx` | Certbot plugin that can edit Nginx config (`certbot --nginx`) |
| `curl`, `ca-certificates`, `procps` | Testing, the system trust store, `ps` / `pgrep` |

The Certbot usecases add two images from Let's Encrypt and one helper:

| Image | Role |
| --- | --- |
| `ghcr.io/letsencrypt/pebble` | **Pebble**, a small ACME server for testing, made by Let's Encrypt. Plays the CA. |
| `ghcr.io/letsencrypt/pebble-challtestsrv` | A DNS server with an HTTP API. Plays your DNS provider ([usecase 05](../usecases/05-certbot-dns01/)). |
| `alpine/openssl` | One-shot job that creates the TLS certificate for Pebble's own API |

No setup publishes a port. You work inside with `docker compose exec box bash`, so several setups can run side by side and nothing collides with a web server on your machine.

## Why Pebble and not Let's Encrypt directly?

Let's Encrypt validates that you control a public domain: it connects to port 80 of your server from the internet, or reads a DNS record in your public zone. That needs a domain, DNS, and an open port, and every failed attempt counts against rate limits.

Pebble speaks the same ACME protocol (RFC 8555), so Certbot runs the same commands. The only differences you will see:

| | Here (Pebble) | Real Let's Encrypt |
| --- | --- | --- |
| `--server` | `https://pebble:14000/dir` | Not needed (the default) |
| Trusting the ACME API | `REQUESTS_CA_BUNDLE=/tls/pebble.crt` | Not needed |
| Names | `*.example.test`, resolved by Docker | Your real domain, resolved by public DNS |
| Issued certificates | Trusted by nobody (new root every Pebble start) | Trusted by browsers |
| Rate limits | None | Yes |

[Going live](06-going-live.md) is the checklist for switching.

## On a real server

Debian and Ubuntu:

```sh
sudo apt install certbot python3-certbot-nginx
certbot --version
systemctl list-timers certbot.timer      # renewal is scheduled by the package
```

The Certbot project itself recommends its **snap** package on many distributions, which follows upstream releases more closely than Debian stable. Pick one; never install both. See the [instructions on certbot.eff.org](https://certbot.eff.org/instructions).

Other ACME clients exist (`acme.sh`, `lego`, and the built-in ACME of [Caddy](../../caddy/) and [Traefik](../../traefik/)). The protocol and the concepts in this section are the same.

## Check your setup

```sh
cd usecases/01-openssl-basics
docker compose up -d --build
docker compose exec box openssl version     # OpenSSL 3.x
docker compose exec box certbot --version   # certbot 4.x
./verify.sh
docker compose down
```

The first build downloads `debian:13` and the packages. Every other setup reuses those layers: the first lines of every `Dockerfile` are identical.
