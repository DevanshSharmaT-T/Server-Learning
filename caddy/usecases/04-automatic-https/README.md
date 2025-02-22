# 04 — Automatic HTTPS

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Goal

Serve the app over HTTPS with a certificate Caddy creates itself, redirect HTTP to HTTPS automatically, and understand what changes when you use a real domain.

## Diagram

```
                   ┌──────────────── Caddy ────────────────┐
curl ──HTTP:8080───┼─> 308 to https://localhost:8443/...    │
curl ──HTTPS:8443──┼─> decrypt ──plain HTTP──> app:80       │
                   │      ▲                                 │
                   │      └─ cert for "localhost", signed by│
                   │         Caddy's local CA (in /data)    │
                   └────────────────────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | Caddy (with `/data` and `/config` volumes) and `app` |
| `Caddyfile` | Global options + one `localhost` site |
| `verify.sh` | Checks redirect, certificate, TLS version, HTTP/2, headers, CA persistence |

Compare with [Nginx usecase 04](../../../nginx/usecases/04-tls/): there is no certificate generation step, no certificate paths, and no redirect server block. That is the point of Caddy.

## Run

```sh
docker compose up -d
curl -I http://localhost:8080
```

```
HTTP/1.1 308 Permanent Redirect
Location: https://localhost:8443/
Server: Caddy
```

Trust Caddy's local CA, then use HTTPS:

```sh
docker compose exec -T caddy cat /data/caddy/pki/authorities/local/root.crt > root.crt
curl --cacert root.crt https://localhost:8443
```

A browser will show a warning at <https://localhost:8443> unless you import `root.crt` into its trust store. That is expected: nobody your browser trusts signed this certificate.

## Walkthrough

### The site address turns HTTPS on

```caddy
localhost {
	reverse_proxy app:80
}
```

Usecases 01–03 used `:80`, a port with no name. Here the address is a **host name**, and that alone makes Caddy:

1. Get a certificate for `localhost`.
2. Serve the site over HTTPS.
3. Add an HTTP listener that redirects every request to HTTPS with `308 Permanent Redirect`.
4. Renew the certificate before it expires.

There is no line in the config for any of those steps. To opt out, use `http://localhost` as the address, or the global option `auto_https off` (or `auto_https disable_redirects` to keep HTTPS but drop the redirect).

### Where the certificate comes from

Caddy picks the issuer from the name:

| Name | Issuer | Trusted by browsers? |
| --- | --- | --- |
| `example.com` (public domain) | ACME: Let's Encrypt, ZeroSSL as fallback | Yes |
| `localhost`, IP addresses, `*.localhost`, `*.internal` and similar non-public names | Caddy's local CA | Only if you install its root |
| Any name with `tls internal` | Caddy's local CA | Only if you install its root |
| Any name, with the `local_certs` global option | Caddy's local CA | Only if you install its root |

The local CA is a real certificate authority that Caddy creates on first use: a root certificate (long-lived), an intermediate, and short-lived leaf certificates signed by the intermediate. All of it lives in `/data/caddy/pki/authorities/local/`.

```caddy
tls internal
```

is the per-site way to say "use the local CA". The global option

```caddy
{
	local_certs
}
```

does the same for every site in the file. A common pattern is `local_certs` in a development Caddyfile and nothing in production, so the same site blocks get real certificates there.

### Ports: `http_port` and `https_port`

```caddy
{
	http_port 8080
	https_port 8443
}
```

In production Caddy uses 80 and 443 and you do not set these. Here the host publishes 8080 and 8443. The automatic redirect is built from `https_port`, so if Caddy listened on 443 inside the container (mapped to 8443 on the host), the redirect would send you to `https://localhost/` on port 443, where nothing answers. Listening on the same numbers inside and outside keeps the redirect correct.

### `skip_install_trust`

On a laptop, Caddy tries to add its root CA to the system trust store (it may ask for your password) so browsers trust local sites automatically. In a container that would only modify the container's own trust store, so it is switched off. You trust the root yourself with `--cacert` or by importing it.

### HSTS

```caddy
header Strict-Transport-Security "max-age=300"
```

Caddy does not send HSTS by default. This tells the browser: for the next 300 seconds, never use plain HTTP for this host, even if the user types `http://`.

**Warning.** Browsers remember HSTS per host name, for all ports. A long `max-age` on `localhost` can break every other `http://localhost` project you run. That is why this usecase uses 5 minutes. In production, start low, then raise to `31536000` (1 year) once you are sure HTTPS works everywhere on the domain.

### Telling the app about HTTPS

The app only sees plain HTTP from Caddy. Caddy sets `X-Forwarded-Proto: https` on its own, so frameworks with a "trust proxy" setting generate correct `https://` links. Nothing to configure.

### TLS defaults

TLS 1.2 and 1.3 only, modern cipher suites, HTTP/2, and HTTP/3 (over UDP, which is why compose publishes `8443/udp`) are all on by default. The `tls` directive's `protocols` and `ciphers` subdirectives exist, but you rarely need them.

### The `/data` volume

```yaml
volumes:
  - caddy_data:/data
```

Everything above, the CA, its private key, the site certificate, lives in `/data`. The last check in `verify.sh` recreates the container and confirms the root CA is the same afterwards. Without the volume, every recreate creates a new CA and your exported `root.crt` stops working. With real domains, losing `/data` is worse: see below.

## Verify

```sh
./verify.sh
```

Inspect the certificate chain:

```sh
openssl s_client -connect localhost:8443 -servername localhost -CAfile root.crt </dev/null 2>/dev/null | grep -E 'subject=|issuer=|Verify return code'
docker compose exec caddy wget -qO- http://localhost:2019/pki/ca/local
```

## Real certificates (production)

For a public domain, the whole config is:

```caddy
{
	email you@example.com
}

example.com {
	reverse_proxy app:80
}
```

With `ports: ["80:80", "443:443", "443:443/udp"]` in compose and the `/data` volume. Then:

1. Caddy sees `example.com` is a public name and uses **ACME**, the protocol Let's Encrypt and ZeroSSL speak.
2. The CA asks Caddy to prove it controls the domain. By default that is the HTTP challenge (the CA fetches a token from `http://example.com/.well-known/acme-challenge/...` on port 80) or the TLS-ALPN challenge (on port 443). Caddy answers both automatically.
3. The CA issues a short-lived certificate (Let's Encrypt: 90 days or less). Caddy stores it in `/data` and renews it in the background well before it expires.

Requirements, all on your side:

- The domain's DNS `A`/`AAAA` record points to the server.
- Ports 80 and 443 are reachable from the internet (firewall, cloud security group).
- `/data` is a persistent volume. Every recreate without it asks for a fresh certificate, and Let's Encrypt rate-limits duplicate certificates per week. Hit the limit and the site has no valid certificate until it resets.

While testing, point Caddy at Let's Encrypt's staging environment, which has much higher limits but issues untrusted certificates:

```caddy
{
	acme_ca https://acme-staging-v02.api.letsencrypt.org/directory
}
```

Wildcard certificates (`*.example.com`) and servers not reachable from the internet need the **DNS challenge**, which needs a Caddy build with a DNS provider plugin (see [install](../../docs/01-install.md#plugins-and-custom-builds)).

## Gotchas

- `curl http://localhost:8443` returns `Client sent an HTTP request to an HTTPS server.`: you used `http://` on the HTTPS port.
- The redirect is `308`, which browsers cache permanently. While experimenting, test with `curl`, not a browser.
- `root.crt` is public and safe to share. The CA's **private key** next to it in `/data` is not: anyone with it can create certificates your machine trusts. Do not copy `/data` around.
- `docker compose down -v` deletes the CA. The next start creates a new one, and the `root.crt` you exported no longer matches.

## Try next

- Change the address to `http://localhost` and see how the redirect and HTTPS listener disappear (`curl -I http://localhost:8080`).
- Add a second site `app.localhost` with its own `respond "second site"`, reload, and test with `curl --cacert root.crt --resolve app.localhost:8443:127.0.0.1 https://app.localhost:8443`.
- Allow TLS 1.3 only. Replace `tls internal` with the block form below, reload, then test `curl --tls-max 1.2 --cacert root.crt https://localhost:8443` (should fail):
  ```caddy
  tls internal {
  	protocols tls1.3
  }
  ```

## Clean up

```sh
docker compose down -v
rm -f root.crt
```
