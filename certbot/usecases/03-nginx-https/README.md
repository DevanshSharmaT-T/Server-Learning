# 03 — Nginx HTTPS: Several Sites, One IP

**Level:** 🟡 Intermediate · **Time:** ~30 min

## Goal

Serve two HTTPS sites from one Nginx on one IP and port, each with its own certificate, chosen by SNI. Redirect HTTP, refuse unknown names, limit TLS versions, and send HSTS.

[Nginx usecase 04](../../../nginx/usecases/04-tls/) covers a single site with a self-signed certificate. This one adds the parts that matter once a server hosts more than one name.

## Diagram

```
                         ┌──────────── Nginx (box) ────────────────────────────┐
 http://*:80  ───────────┼─> 301 https://<same host><same path>                │
                         │                                                     │
 https, SNI app.example.test ──> app.fullchain.pem ──> "app site"              │
 https, SNI api.example.test ──> api.fullchain.pem ──> "api site"              │
 https, SNI anything else    ──> ssl_reject_handshake: no certificate at all   │
                         └─────────────────────────────────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `Dockerfile` | Same base as every setup here, plus the files below |
| `docker-compose.yml` | One service, `box`. No ports published. |
| `bin/make-certs.sh` | Local CA as in [usecase 02](../02-local-ca/), then one certificate per site |
| `bin/start.sh` | Runs `make-certs.sh` once, then Nginx in the foreground |
| `ext/*.ext` | X.509 extensions (the script adds `subjectAltName` per site) |
| `nginx/site.conf` | Redirect server, reject server, two HTTPS sites |
| `nginx/tls.conf` | Shared TLS settings, installed as `/etc/nginx/snippets/learn-tls.conf` |
| `verify.sh` | Checks redirect, SNI, rejection, TLS versions, HTTP/2, HSTS |

## Run

```sh
docker compose up -d --build
docker compose exec box bash
```

Inside, a shortcut that trusts the local root and points both names at 127.0.0.1:

```sh
alias c='curl --cacert /root/ca/root.crt --resolve app.example.test:443:127.0.0.1 --resolve api.example.test:443:127.0.0.1 --resolve other.example.test:443:127.0.0.1'
c https://app.example.test/      # app site, TLSv1.3, SNI app.example.test
c https://api.example.test/      # api site, TLSv1.3, SNI api.example.test
```

## Walkthrough

### SNI: the name comes before the certificate

The certificate is sent during the TLS handshake, before any HTTP request, so Nginx cannot use the `Host:` header to choose it. Clients send the wanted name in the handshake itself: **SNI** (Server Name Indication). Nginx matches it against `server_name`.

```sh
for n in app api; do
  openssl s_client -connect 127.0.0.1:443 -servername $n.example.test </dev/null 2>/dev/null \
    | openssl x509 -noout -subject
done
# subject=CN = app.example.test
# subject=CN = api.example.test
```

`$ssl_server_name` in Nginx holds the SNI value; the sites print it.

### Unknown names: reject, do not guess

```nginx
server {
    listen 443 ssl default_server;
    include /etc/nginx/snippets/learn-tls.conf;
    ssl_reject_handshake on;
}
```

Without this block, the **first** HTTPS server becomes the default: a request for `other.example.test`, or for the bare IP, would receive the app certificate. That leaks which sites you host and produces confusing name-mismatch errors. With `ssl_reject_handshake on` (Nginx 1.19.4+) the handshake fails with no certificate:

```sh
c https://other.example.test/
# curl: (35) ... unrecognized name     (wording depends on the curl and OpenSSL versions)
```

### Redirect HTTP

```nginx
server {
    listen 80 default_server;
    return 301 https://$host$request_uri;
}
```

One server for all names: `$host` keeps the name the client asked for, `$request_uri` keeps path and query.

```sh
curl -sI -H 'Host: api.example.test' 'http://127.0.0.1/a?b=1' | grep -i location
# Location: https://api.example.test/a?b=1
```

### Shared TLS settings in a snippet

```nginx
ssl_protocols TLSv1.2 TLSv1.3;
ssl_session_cache   shared:SSL:10m;
ssl_session_timeout 1d;
ssl_session_tickets off;
```

Each HTTPS `server` includes `/etc/nginx/snippets/learn-tls.conf`. Debian's packaged `/etc/nginx/nginx.conf` has its own SSL settings at `http` level (the `grep` below shows them). A file in `conf.d/` is included at that same level, where a second `ssl_protocols` is a duplicate error; inside `server` it overrides cleanly.

```sh
grep -n ssl_ /etc/nginx/nginx.conf
c --tls-max 1.2 https://app.example.test/          # app site, TLSv1.2, ...
openssl s_client -connect 127.0.0.1:443 -servername app.example.test -tls1_1 </dev/null
# fails: neither side allows TLS 1.1 any more
```

For ciphers and a reviewed baseline, use the [Mozilla SSL Configuration Generator](https://ssl-config.mozilla.org/).

### HSTS

```sh
c -I https://app.example.test/ | grep -i strict
# strict-transport-security: max-age=300
```

300 seconds while learning. Browsers apply HSTS per host name, so a long value on a name you later want to serve over plain HTTP locks you out until it expires. In production, raise it step by step to `31536000` (1 year) once every subdomain has HTTPS.

### HTTP/2

```sh
c -sI --http2 https://app.example.test/ | head -1  # HTTP/2 200
```

`http2 on;` (Nginx 1.25.1+) per server. Browsers use HTTP/2 only over TLS, negotiated with ALPN in the same handshake.

## Verify

```sh
./verify.sh
```

## Gotchas

- **The first HTTPS server is the default** unless one is marked `default_server`. Always define the default yourself.
- **`add_header` inside a `location`** drops every `add_header` from the `server` level for that location, including HSTS.
- **One certificate, many names** is the other way to do this: a single certificate whose `subjectAltName` lists both names (or a wildcard, [usecase 05](../05-certbot-dns01/)). Separate certificates keep sites independent: renewing or revoking one does not touch the other.
- **`nginx -t` before reload.** A missing certificate file stops Nginx from reloading, and from starting after the next reboot.

## Try next

- Remove the `default_server` reject block, reload (`nginx -t && nginx -s reload`), and run `c https://other.example.test/` again. Which certificate comes back?
- Set `ssl_protocols TLSv1.3;` in the snippet and test `--tls-max 1.2`.
- Issue one certificate with both names and serve both sites with it.

## Clean up

```sh
docker compose down
```
