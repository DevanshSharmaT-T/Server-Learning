# 04 — TLS Termination

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Goal

Serve the app over HTTPS, redirect HTTP to HTTPS, and pass plain HTTP to the backend (TLS termination), all in one HAProxy frontend.

## Diagram

```
                  ┌───────────────── HAProxy: frontend web ─────────────────┐
curl ──HTTP:8080──┼─> not ssl_fc → 301 to https://localhost:8443/...         │
curl ──HTTPS:8443─┼─> decrypt (server.pem) ──plain HTTP──> backend app ──> app:80
                  └─────────────────────────────────────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | `certgen` (one-shot), HAProxy, `app` |
| `haproxy.cfg` | One frontend with an HTTP and an HTTPS `bind`, redirect, forwarded headers |
| `certs/` | Created on first run. Never commit private keys. |
| `verify.sh` | Checks the PEM, redirect, TLS version, HTTP/2, headers |

## Run

```sh
docker compose up -d
curl -I http://localhost:8080
curl --cacert certs/server.crt https://localhost:8443
```

`certgen` runs before HAProxy (`condition: service_completed_successfully`). It writes a self-signed certificate valid for `localhost` and `127.0.0.1`, then combines certificate and key into `certs/server.pem`.

A browser will show a warning at <https://localhost:8443> because nobody it trusts signed this certificate. That is expected for self-signed certs.

## Walkthrough

### One PEM file: certificate + key

```sh
cat server.crt server.key > server.pem
```

Nginx takes the certificate and key as two directives. HAProxy's `crt` takes **one file** containing, in order:

1. Your certificate
2. Intermediate certificates (for real certs; Let's Encrypt's `fullchain.pem` already has 1 and 2)
3. The private key

```sh
grep -- '-----BEGIN' certs/server.pem
```

```
-----BEGIN CERTIFICATE-----
-----BEGIN PRIVATE KEY-----
```

HAProxy can also find the key in a separate file named like the certificate plus `.key` (`server.pem.key`), but the single-file form is what you will see in most guides. `crt` can also point to a **directory**: HAProxy loads every certificate in it and picks the right one per host name using SNI.

The file must be readable by the user HAProxy runs as. In the official image that is the unprivileged `haproxy` user, which is why `certgen` makes the file readable.

### Two `bind` lines, one frontend

```haproxy
frontend web
    bind :8080
    bind :8443 ssl crt /usr/local/etc/haproxy/certs/server.pem alpn h2,http/1.1
```

- `ssl crt <file>` turns on TLS for that port.
- `alpn h2,http/1.1` offers HTTP/2 during the TLS handshake. Clients that support it use it; HAProxy still talks HTTP/1.1 to the app.
- Both ports share the same rules and backends. Rules that should only apply to one of them test `ssl_fc` ("frontend connection is SSL/TLS").

### Redirect HTTP to HTTPS

```haproxy
http-request redirect prefix https://%[req.hdr(host),field(1,:)]:8443 code 301 unless { ssl_fc }
```

`unless { ssl_fc }` means: only for requests that did not arrive over TLS. `redirect prefix` builds `Location` from the prefix plus the original path and query string.

The prefix is only this long because this usecase runs on port 8443. With standard ports, the usual one-liner is:

```haproxy
http-request redirect scheme https code 301 unless { ssl_fc }
```

`redirect scheme` keeps the `Host` header as is, which would be `localhost:8080` here, and send you to the wrong port.

`301` is permanent and cached by browsers; use `302` while experimenting.

### TLS settings

```haproxy
global
    ssl-default-bind-options ssl-min-ver TLSv1.2 no-tls-tickets
```

- `ssl-default-bind-*` in `global` applies to every `bind ... ssl` line, so you set your TLS policy once.
- TLS 1.0/1.1 are deprecated; all current clients support 1.2+.
- Ciphers: HAProxy's defaults are reasonable. For a reviewed config, the [Mozilla SSL Configuration Generator](https://ssl-config.mozilla.org/) has an HAProxy option that produces the `ssl-default-bind-ciphers` and `ssl-default-bind-ciphersuites` lines.

### HSTS

```haproxy
http-response set-header Strict-Transport-Security "max-age=300" if { ssl_fc }
```

Tells the browser: for the next 300 seconds, never use plain HTTP for this host, even if the user types `http://`. Browsers ignore HSTS received over plain HTTP, so it is only sent on TLS connections.

**Warning.** Browsers remember HSTS per host name, for all ports. A long `max-age` on `localhost` can break every other `http://localhost` project you run. That is why this usecase uses 5 minutes. In production, start low, then raise to `31536000` (1 year) once you are sure HTTPS works everywhere on the domain.

### Telling the app about HTTPS

```haproxy
option forwardfor
http-request set-header X-Forwarded-Proto https if { ssl_fc }
```

The app only sees plain HTTP from HAProxy. Without `X-Forwarded-Proto` it would generate `http://` links and redirects. Most frameworks have a "trust proxy" setting that reads it.

### TLS in the logs

```
172.18.0.1:40112 [21/Dec/2026:10:15:32.481] web~ app/app1 0/0/0/1/1 200 412 - - ---- 1/1/0/0/0 0/0 "GET / HTTP/2.0"
```

The `~` after the frontend name means the client connection used TLS.

## Verify

```sh
./verify.sh
```

Inspect the certificate:

```sh
openssl x509 -in certs/server.crt -noout -subject -dates -ext subjectAltName
curl -v --cacert certs/server.crt https://localhost:8443 2>&1 | grep -E 'SSL connection|subject|expire|ALPN'
```

## Real certificates (production)

Self-signed is for learning only. For a public domain, get a certificate from Let's Encrypt (for example with [Certbot](https://certbot.eff.org/) in standalone or webroot mode), then build the PEM HAProxy needs:

```sh
cat /etc/letsencrypt/live/example.com/fullchain.pem \
    /etc/letsencrypt/live/example.com/privkey.pem \
  > /etc/haproxy/certs/example.com.pem
systemctl reload haproxy
```

Run the same two commands from a Certbot deploy hook so they happen after every renewal. Recent HAProxy versions also include a built-in ACME client; check the documentation for your version before relying on it.

## Gotchas

- Private keys must not be world-readable and must never be committed. `certs/` is in `.gitignore`. The `644` in this usecase is only acceptable because the certificate is throwaway and local.
- A PEM with only the certificate (no key) fails at startup. The alert names the file; read it.
- A leaf certificate without intermediates works in some browsers and fails in others and in `curl`. Always include the chain.
- HAProxy reads certificates at start and reload only. After renewing, reload (or update it live with the Runtime API's `set ssl cert` / `commit ssl cert` commands).

## Try next

- Change `301` to `308` and compare what happens to a `POST` redirect (`curl -X POST -I http://localhost:8080`).
- Restrict to TLS 1.3 only (`ssl-min-ver TLSv1.3`), then test `curl --tls-max 1.2 --cacert certs/server.crt https://localhost:8443`.
- Add a second HTTPS `bind` without `alpn` on port 9443 (publish it in `docker-compose.yml` too), and compare `curl -sI --http2` against both ports.

## Clean up

```sh
docker compose down
rm -rf certs
```

On Linux, `certs/` is created by the container and owned by root. If `rm` says `Permission denied`:

```sh
docker run --rm -v "$PWD:/w" alpine rm -rf /w/certs
```
