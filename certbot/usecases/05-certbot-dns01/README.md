# 05 — Certbot with DNS-01 and a Wildcard

**Level:** 🔴 Advanced · **Time:** ~30 min

## Goal

Get a wildcard certificate for `*.example.test` by proving control of the **DNS zone** instead of a web server. Certbot's hooks publish a TXT record through an API, the way you would with a real DNS provider.

## Diagram

```
 box                          challtestsrv                  pebble
 ───                          ────────────                  ──────
 certbot ── 1. order *.example.test ──────────────────────> :14000 ACME API
 certbot <─ 2. token ───────────────────────────────────── 
 dns-auth.sh ── 3. POST /set-txt ──> :8055 HTTP API
                                     :8053 DNS <── 4. TXT? ── validation (DNS-01)
 certbot <─ 5. certificate ─────────────────────────────── 
 dns-cleanup.sh ── 6. /clear-txt ──> :8055
 Nginx :443 serves *.example.test
```

## Files

| File | Purpose |
| --- | --- |
| `Dockerfile` | Same base as every setup here, plus the files below |
| `docker-compose.yml` | `certgen`, `challtestsrv`, `pebble` (with `-dnsserver`), `box`. No ports published. |
| `pebble-config.json` | Same as [usecase 04](../04-certbot-http01/) |
| `bin/start.sh` | Certbot with the manual authenticator and hooks, then Nginx |
| `bin/dns-auth.sh` | Auth hook: sets the TXT record |
| `bin/dns-cleanup.sh` | Cleanup hook: removes it |
| `nginx/https.conf` | One server for `*.example.test` |
| `verify.sh` | Checks the wildcard, the hooks, and two subdomains |

## Run

```sh
docker compose up -d --build
docker compose logs -f box        # Ctrl+C when Nginx runs
docker compose exec box bash
```

## Walkthrough

### HTTP-01 vs DNS-01

| | HTTP-01 ([usecase 04](../04-certbot-http01/)) | DNS-01 (here) |
| --- | --- | --- |
| Proof | A file at `http://<name>/.well-known/acme-challenge/<token>` | A TXT record at `_acme-challenge.<name>` |
| Needs | Port 80 reachable from the internet | Write access to the DNS zone, usually an API token |
| Wildcards | No | **Yes**, the only way |
| Server must be public | Yes | No: works for internal hosts |
| Risk | Low | The DNS API token can change your whole zone. Scope it as narrowly as your provider allows. |

### The command

```sh
certbot certonly --manual --preferred-challenges dns \
  --manual-auth-hook /usr/local/bin/dns-auth.sh \
  --manual-cleanup-hook /usr/local/bin/dns-cleanup.sh \
  -d '*.example.test' --cert-name example.test \
  --server https://pebble:14000/dir \
  --agree-tos --register-unsafely-without-email --non-interactive
```

- `--manual`: Certbot does not know how to publish the proof; the hooks do.
- `'*.example.test'` in quotes, or the shell expands the `*`.
- `--cert-name example.test`: the directory name under `live/`, independent of the names on the certificate.

### The hooks

```sh
cat /usr/local/bin/dns-auth.sh
cat /var/log/dns-hooks.log
```

Certbot sets environment variables before running a hook:

| Variable | Value here |
| --- | --- |
| `CERTBOT_DOMAIN` | `example.test`: the wildcard's base name, without `*.` |
| `CERTBOT_VALIDATION` | The value the TXT record must contain |

The record name is `_acme-challenge.example.test.` for both `example.test` and `*.example.test`. The trailing dot makes it an absolute DNS name.

Newer Certbot versions also set `CERTBOT_IDENTIFIER` and keep `CERTBOT_DOMAIN` for compatibility. The hooks use `CERTBOT_DOMAIN`, which works with Debian 13's Certbot 4.0.

### Play with challtestsrv

challtestsrv stands in for your DNS provider's API. Set and clear a record yourself:

```sh
curl -d '{"host":"_acme-challenge.test.example.test.","value":"hello"}' http://challtestsrv:8055/set-txt
curl -d '{"host":"_acme-challenge.test.example.test."}' http://challtestsrv:8055/clear-txt
```

Pebble was started with `-dnsserver challtestsrv:8053`, so every lookup it makes goes there. That includes A records: for a name it has no record for, challtestsrv answers with its default address (`127.0.0.1`). HTTP-01 would therefore fail in this setup unless you also call `/add-a`.

### Wildcard rules

```sh
openssl x509 -in /etc/letsencrypt/live/example.test/cert.pem -noout -ext subjectAltName
# DNS:*.example.test
```

`*.example.test` covers `app.example.test` and `api.example.test`, **not** `example.test` itself and **not** `a.b.example.test`. Try it:

```sh
R='--resolve app.example.test:443:127.0.0.1 --resolve example.test:443:127.0.0.1'
curl -s --cacert /tls/pebble.crt https://pebble:15000/roots/0 > /root/pebble-root.pem
curl --cacert /root/pebble-root.pem $R https://app.example.test/     # hello from app.example.test, ...
curl --cacert /root/pebble-root.pem $R https://example.test/         # curl: (60) ... no alternative certificate subject name matches ...
```

To cover the bare name too, add `-d example.test`. Both names then need a TXT value at the same `_acme-challenge.example.test`, so your hook must **add** a record, not replace the existing one. Many DNS APIs replace by default; check yours.

### Renewal runs the hooks again

```sh
grep -E 'authenticator|hook' /etc/letsencrypt/renewal/example.test.conf
certbot renew --dry-run --no-random-sleep-on-renew --server https://pebble:14000/dir
tail -4 /var/log/dns-hooks.log
```

`--dry-run` normally tests against the Let's Encrypt staging server; `--server` points it at Pebble. The hook paths are saved in the renewal config. `--manual` without hooks cannot renew unattended: someone would have to create the TXT record by hand every time.

## Verify

```sh
./verify.sh
```

## Gotchas

- **DNS propagation.** Real providers need seconds to minutes before every authoritative server has the record. The validation may happen before that. Provider plugins (`certbot-dns-cloudflare`, `certbot-dns-route53`, ...) wait for you; a hand-written hook must `sleep` or poll.
- **CNAME delegation**: `_acme-challenge.example.com` can be a CNAME into a separate zone that only the ACME client may change. That keeps the powerful main-zone token off the server.
- **CAA records** (`example.com. CAA 0 issue "letsencrypt.org"`) restrict which CAs may issue. A wrong CAA blocks issuance with both challenge types.
- **Hooks run as root** with the environment Certbot gives them. Keep secrets in a file readable by root only, not in the hook's command line.

## Try next

- Add `-d example.test` to the command (with `--expand`) and see whether both validations pass. Read `/var/log/dns-hooks.log`.
- Break the auth hook (wrong port) and read the error in `/var/log/letsencrypt/letsencrypt.log`.
- Install the provider plugin for your real DNS host on a test machine and compare its options with these hooks.

## Clean up

```sh
docker compose down -v
```
