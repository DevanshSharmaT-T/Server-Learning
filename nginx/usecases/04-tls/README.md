# 04 — TLS / HTTPS

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Goal

Serve the app over HTTPS, redirect HTTP to HTTPS, and pass plain HTTP to the backend (TLS termination).

## Diagram

```
                  ┌──────────── Nginx ────────────┐
curl ──HTTP:8080──┼─> 301 to https://...:8443      │
curl ──HTTPS:8443─┼─> decrypt ──plain HTTP──> app:80
                  └────────────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | `certgen` (one-shot), Nginx, `app` |
| `nginx.conf` | Redirect server + HTTPS server |
| `certs/` | Created on first run. Never commit private keys. |
| `verify.sh` | Checks redirect, TLS version, HTTP/2, headers |

## Run

```sh
docker compose up -d
curl -I http://localhost:8080
curl --cacert certs/server.crt https://localhost:8443
```

`certgen` runs before Nginx (`condition: service_completed_successfully`) and writes a self-signed certificate valid for `localhost` and `127.0.0.1`.

A browser will show a warning at <https://localhost:8443> because nobody it trusts signed this certificate. That is expected for self-signed certs.

## Walkthrough

### Redirect server

```nginx
server {
    listen 80;
    return 301 https://$host:8443$request_uri;
}
```

A whole `server` block whose only job is redirecting. `$request_uri` keeps path and query string. `301` is permanent and cached by browsers; use `302` while experimenting.

### TLS server

```nginx
listen 443 ssl;
http2 on;
ssl_certificate     /etc/nginx/certs/server.crt;
ssl_certificate_key /etc/nginx/certs/server.key;
```

- `ssl` on `listen` turns on TLS for that port.
- `http2 on;` enables HTTP/2 (since Nginx 1.25.1; older versions used `listen 443 ssl http2;`).
- `ssl_certificate` must contain the full chain for real certs: your certificate first, then intermediates. Let's Encrypt's `fullchain.pem` is already in that order.

### Protocols and sessions

```nginx
ssl_protocols TLSv1.2 TLSv1.3;
ssl_session_cache   shared:SSL:10m;
ssl_session_timeout 1d;
ssl_session_tickets off;
```

- TLS 1.0/1.1 are deprecated; all current clients support 1.2+.
- The session cache (10 MB holds about 40,000 sessions) lets returning clients skip the expensive part of the handshake.
- Ciphers: Nginx's defaults are reasonable. For a reviewed config, use the [Mozilla SSL Configuration Generator](https://ssl-config.mozilla.org/).

### HSTS

```nginx
add_header Strict-Transport-Security "max-age=300" always;
```

Tells the browser: for the next 300 seconds, never use plain HTTP for this host, even if the user types `http://`.

**Warning.** Browsers remember HSTS per host name, for all ports. A long `max-age` on `localhost` can break every other `http://localhost` project you run. That is why this usecase uses 5 minutes. In production, start low, then raise to `31536000` (1 year) once you are sure HTTPS works everywhere on the domain.

### Telling the app about HTTPS

```nginx
proxy_set_header X-Forwarded-Proto $scheme;
```

The app only sees plain HTTP from Nginx. Without this header it would generate `http://` links and redirects. Most frameworks have a "trust proxy" setting that reads it.

## Verify

```sh
./verify.sh
```

Inspect the certificate:

```sh
openssl x509 -in certs/server.crt -noout -subject -dates -ext subjectAltName
curl -v --cacert certs/server.crt https://localhost:8443 2>&1 | grep -E 'SSL connection|subject|expire'
```

## Real certificates (production)

Self-signed is for learning only. For a public domain, use Let's Encrypt:

```sh
sudo apt install certbot python3-certbot-nginx
sudo certbot --nginx -d example.com -d www.example.com
```

Certbot edits your Nginx config, adds `ssl_certificate /etc/letsencrypt/live/example.com/fullchain.pem;`, and installs a timer that renews every 60–90 days. Check renewal with `sudo certbot renew --dry-run`.

## Gotchas

- Private keys must not be world-readable and must never be committed. `certs/` is in `.gitignore`.
- `ssl_certificate` with only the leaf cert (no intermediates) works in some browsers and fails in others and in `curl`. Always use the full chain.
- Changing a certificate file needs `nginx -s reload`; Nginx reads certs only at start and reload.
- `add_header` in a `location` drops the server-level HSTS header for that location.

## Try next

- Change `301` to `308` and compare what happens to a `POST` redirect (`curl -X POST -I http://localhost:8080`).
- Restrict to TLS 1.3 only, then test `curl --tls-max 1.2 -k https://localhost:8443`.
- Add a `location /api/` that serves `return 200` with `add_header X-Test 1;` and check that HSTS disappears there.

## Clean up

```sh
docker compose down
rm -rf certs
```

On Linux, `certs/` is created by the container and owned by root. If `rm` says `Permission denied`:

```sh
docker run --rm -v "$PWD:/w" alpine rm -rf /w/certs
```
