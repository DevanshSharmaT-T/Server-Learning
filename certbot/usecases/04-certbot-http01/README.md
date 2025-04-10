# 04 — Certbot with HTTP-01

**Level:** 🟡 Intermediate · **Time:** ~30 min

## Goal

Get a certificate the way you would from Let's Encrypt: Certbot proves control of `www.example.test` over HTTP-01 and installs nothing by itself; Nginx then serves the result. The CA is **Pebble**, Let's Encrypt's own ACME test server, running next to the box. Same protocol, same Certbot commands, no domain or internet needed.

## Diagram

```
 ┌─ box (www.example.test) ───────────────┐        ┌─ pebble ──────────────────┐
 │ certbot ── 1. new order ───────────────┼──TLS──>│ :14000 ACME API           │
 │         <─ 2. token ───────────────────┼────────│                           │
 │ writes /var/www/acme/.well-known/      │        │                           │
 │        acme-challenge/<token>          │        │                           │
 │ Nginx :80 <── 3. GET /.well-known/... ─┼────────│ validation (HTTP-01)      │
 │ certbot ── 4. CSR ─────────────────────┼───────>│ signs with its            │
 │         <─ 5. certificate + chain ─────┼────────│ intermediate              │
 │ /etc/letsencrypt/live/www.example.test │        │ :15000 management API     │
 │ Nginx :443 serves fullchain.pem        │        │        (/roots/0)         │
 └────────────────────────────────────────┘        └───────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `Dockerfile` | Same base as every setup here, plus the files below |
| `docker-compose.yml` | `certgen` (one-shot), `pebble`, `box`. No ports published. |
| `pebble-config.json` | Pebble settings: validate on port 80, 90-day certificates |
| `bin/start.sh` | Nginx on :80, Certbot on first start, then HTTPS on |
| `nginx/acme.conf` | Port 80: challenge files, redirect for everything else |
| `nginx/https.conf` | Port 443 with the Certbot certificate, copied in after issuance |
| `verify.sh` | Checks the files Certbot made, the challenge path, HTTPS |

## Run

```sh
docker compose up -d --build
docker compose logs -f box        # watch Certbot, Ctrl+C when Nginx runs
docker compose exec box bash
```

## Walkthrough

### The pieces around Pebble

| Piece | Why |
| --- | --- |
| `certgen` | Pebble's API is HTTPS only. This job makes a self-signed certificate for the name `pebble` (as in [usecase 01](../01-openssl-basics/)) into the volume `pebble-tls`, once. |
| `REQUESTS_CA_BUNDLE=/tls/pebble.crt` | Certbot uses Python `requests`, which reads this variable. Without it: `certificate verify failed`. With real Let's Encrypt you never set it. |
| `"httpPort": 80` | Pebble validates on 5002 by default. Let's Encrypt always uses 80. |
| `PEBBLE_VA_NOSLEEP=1` | Pebble waits up to 15 s before each validation, on purpose. Off here. |
| `PEBBLE_WFE_NONCEREJECT=0` | Pebble rejects 5% of requests with `badNonce` to test client retries. Off here. |
| Network alias `www.example.test` | Docker's DNS points the name at the box. For a real domain this is your public DNS record. |

### The command

From `bin/start.sh`:

```sh
certbot certonly --webroot -w /var/www/acme -d www.example.test \
  --server https://pebble:14000/dir \
  --agree-tos --register-unsafely-without-email --non-interactive
```

| Part | Meaning |
| --- | --- |
| `certonly` | Get the certificate, do not edit any web server config |
| `--webroot -w /var/www/acme` | Prove control by writing a file into a directory a running web server already serves |
| `-d www.example.test` | Names on the certificate. Repeat `-d` for more. |
| `--server` | The ACME directory URL. **The only change** compared to Let's Encrypt production. |
| `--register-unsafely-without-email` | No contact address on the account. For real use, `-m you@example.com`. |
| `--non-interactive` | Never ask; fail instead. For scripts. |

The log of that run:

```sh
docker compose logs box | grep -A3 'Successfully received certificate'
less /var/log/letsencrypt/letsencrypt.log        # every ACME request and answer
```

### HTTP-01, step by step

1. Certbot creates an ACME **account** (a key pair under `/etc/letsencrypt/accounts/`), then an **order** for `www.example.test`.
2. Pebble answers with a challenge **token**.
3. Certbot writes `/var/www/acme/.well-known/acme-challenge/<token>`, containing the token plus the account key's fingerprint.
4. Pebble connects to `http://www.example.test:80/.well-known/acme-challenge/<token>` and compares.
5. Certbot sends a **CSR** with a fresh key; Pebble signs it. Certbot removes the challenge file.

```nginx
location /.well-known/acme-challenge/ {
    root /var/www/acme;
}
```

`root` appends the full request path: `/var/www/acme` + `/.well-known/acme-challenge/<token>`. Getting this wrong is [Lab 05](../../labs/05-http01-challenge-fails/). Everything else on port 80 redirects to HTTPS; the challenge location is the exception, so it works before HTTPS exists.

Test the path by hand:

```sh
mkdir -p /var/www/acme/.well-known/acme-challenge
echo ok > /var/www/acme/.well-known/acme-challenge/test
curl -H 'Host: www.example.test' http://127.0.0.1/.well-known/acme-challenge/test     # ok
```

### What Certbot leaves behind

```sh
certbot certificates
tree -L 2 /etc/letsencrypt 2>/dev/null || find /etc/letsencrypt -maxdepth 2 | sort
ls -l /etc/letsencrypt/live/www.example.test/
```

| Path | Content |
| --- | --- |
| `live/<name>/fullchain.pem` | Certificate + intermediate. **Nginx `ssl_certificate`.** |
| `live/<name>/privkey.pem` | Private key. **Nginx `ssl_certificate_key`.** |
| `live/<name>/cert.pem`, `chain.pem` | Certificate alone, intermediate alone |
| `archive/<name>/` | Every version: `cert1.pem`, `cert2.pem`, ... `live/` links to the newest. |
| `renewal/<name>.conf` | How to renew: server, authenticator, webroot path |
| `accounts/` | ACME account keys, one directory per ACME server |

```sh
cat /etc/letsencrypt/renewal/www.example.test.conf
openssl x509 -in /etc/letsencrypt/live/www.example.test/cert.pem -noout -issuer -dates -ext subjectAltName
```

The issuer is Pebble's intermediate. Its name contains `Pebble`, plus a random suffix.

### Trusting Pebble's certificates

Pebble creates a new root and intermediate **every time it starts**. Fetch the current root from the management API:

```sh
curl -s --cacert /tls/pebble.crt https://pebble:15000/roots/0 > /root/pebble-root.pem
curl --cacert /root/pebble-root.pem --resolve www.example.test:443:127.0.0.1 https://www.example.test/
# hello from www.example.test, certificate by Certbot
```

After `docker compose restart pebble`, that root no longer matches the certificate on disk. Real CAs keep their roots for many years.

## Verify

```sh
./verify.sh
```

## Gotchas

- **Point Nginx at `live/`**, never at `archive/` or a copy. Renewals change `live/` links only.
- **Port 80 must be reachable** from the CA for HTTP-01, even if the site is HTTPS only. A firewall rule or a redirect that loses the path breaks issuance.
- **Rate limits**: Pebble has none. Let's Encrypt production does (duplicate certificates, failed validations per hour). Test against the staging server first: [Going live](../../docs/06-going-live.md).
- **HTTP-01 cannot issue wildcards.** For `*.example.test` see [usecase 05](../05-certbot-dns01/).
- `--webroot` needs a running web server. `--standalone` starts Certbot's own on port 80, which fails while Nginx holds that port.

## Try next

- Add a second name: `certbot certonly --webroot -w /var/www/acme -d www.example.test -d example.test --server https://pebble:14000/dir --expand -n` (add an alias `example.test` in `docker-compose.yml` first, and recreate).
- Let Certbot edit Nginx instead: `certbot --nginx -d www.example.test --server https://pebble:14000/dir -n --agree-tos --register-unsafely-without-email`, then read `/etc/nginx/conf.d/acme.conf` again.
- `certbot show_account --server https://pebble:14000/dir`.

## Clean up

```sh
docker compose down -v        # -v also removes the volume with Pebble's API certificate
```
