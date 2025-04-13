# 06 — Renewal

**Level:** 🔴 Advanced · **Time:** ~30 min

## Goal

Watch certificates renew by themselves, and make the web server pick up each new one without a restart. Learn when `certbot renew` actually renews, what `--dry-run` and `--force-renewal` do, and how deploy hooks work.

Certificates from this Pebble live **10 minutes**, so a renewal happens about every 5 minutes instead of every 60 days.

## Diagram

```
 ┌─ box ─────────────────────────────────────────────────────────────────────┐
 │ loop: every 60 s ── certbot renew ── due? ── no ──> nothing               │
 │                                       │                                   │
 │                                      yes ── HTTP-01 with Pebble           │
 │                                              archive/.../certN.pem        │
 │                                              live/ links move to N        │
 │                                              renewal-hooks/deploy/        │
 │                                                reload-nginx.sh            │
 │                                                  └─ nginx -s reload       │
 │ Nginx :443 ── new certificate, same process, no dropped connections       │
 └───────────────────────────────────────────────────────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `Dockerfile` | Same as [usecase 04](../04-certbot-http01/), plus the deploy hook |
| `docker-compose.yml` | `certgen`, `pebble`, `box`, as in usecase 04 |
| `pebble-config.json` | `"validityPeriod": 600`: 10-minute certificates |
| `bin/start.sh` | As in usecase 04, plus a renewal loop in the background |
| `hooks/reload-nginx.sh` | Deploy hook, installed in `/etc/letsencrypt/renewal-hooks/deploy/` |
| `nginx/*.conf` | Same as usecase 04 |
| `verify.sh` | Dry run, forced renewal, hook, new serial served |

## Run

```sh
docker compose up -d --build
docker compose exec box bash
```

## Walkthrough

### When is a certificate "due"?

```sh
certbot certificates
# ... Expiry Date: ... (VALID: ...)
```

Certbot 4.0 (Debian 13) renews a certificate when **less than 1/3 of its lifetime** remains, or **1/2** for certificates that live 10 days or less. For a 90-day certificate that means about 30 days before expiry. For these 10-minute certificates: after about 5 minutes.

```sh
certbot renew --no-random-sleep-on-renew
# Certificate not yet due for renewal ... No renewals were attempted.
```

Older Certbot versions used a fixed 30 days. A `renew_before_expiry` line in `/etc/letsencrypt/renewal/<name>.conf` overrides the rule per certificate.

### The renewal loop

```sh
cat /usr/local/bin/start.sh | sed -n '/Stand-in/,/^) &/p'
ps -ef | grep -v grep | grep 'sleep 60'
```

A loop is the stand-in for a scheduler. On a real Debian server, the package installs both:

```sh
cat /usr/lib/systemd/system/certbot.timer /usr/lib/systemd/system/certbot.service
cat /etc/cron.d/certbot
```

Read the cron file: it is written so that it does not run a second time on machines where systemd's timer is in charge. See [systemd usecase 04](../../../systemd/usecases/04-timers/) for timers. `systemctl list-timers certbot.timer` shows the next run.

`--no-random-sleep-on-renew`: when `certbot renew` runs without a terminal (cron, timers, this loop), it first sleeps a random time, up to several minutes, so that millions of servers do not hit Let's Encrypt at the same second. Fine in production; off here so you can watch.

### Watch a renewal happen

```sh
cat /var/log/deploy-hook.log 2>/dev/null; ls /etc/letsencrypt/archive/www.example.test/
# wait 5-6 minutes, then again:
cat /var/log/deploy-hook.log; ls /etc/letsencrypt/archive/www.example.test/
ls -l /etc/letsencrypt/live/www.example.test/
```

`archive/` gains `cert2.pem`, `chain2.pem`, `fullchain2.pem`, `privkey2.pem`; the `live/` links now point at the `2` files. Nginx config never changes.

### Deploy hooks

```sh
cat /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh
```

| Hook | Runs | Typical use |
| --- | --- | --- |
| `pre` (`--pre-hook`, `renewal-hooks/pre/`) | Before renewal attempts | Stop a server that holds port 80 (`--standalone`) |
| `deploy` (`--deploy-hook`, `renewal-hooks/deploy/`) | After **each successful** renewal | Reload Nginx, copy the certificate to another service |
| `post` (`--post-hook`, `renewal-hooks/post/`) | After renewal attempts | Start the server again |

Deploy hooks get `RENEWED_LINEAGE` (the `live/` directory) and `RENEWED_DOMAINS` (space-separated names).

Why reload is required: Nginx reads certificate files at start and at reload only. Without the hook, it would serve the old certificate from memory until it expires. `nginx -s reload` starts new workers with the new file and lets old ones finish their connections: no downtime.

The hook runs `nginx -t` first. A broken config then fails the hook, visibly in the log, instead of leaving Nginx unable to start at the next reboot.

### Test without waiting: dry run and forced renewal

```sh
certbot renew --dry-run --no-random-sleep-on-renew --server https://pebble:14000/dir
```

`--dry-run` gets a test certificate and **saves nothing**: no new files, deploy hooks do not run (add `--run-deploy-hooks` to test them too). It normally uses the Let's Encrypt **staging** server; `--server` sends it to Pebble here. Run it after every change to the web server, firewall, or DNS: it catches a broken renewal months before the certificate expires.

```sh
certbot renew --force-renewal --no-random-sleep-on-renew
tail -1 /var/log/deploy-hook.log
openssl s_client -connect 127.0.0.1:443 -servername www.example.test </dev/null 2>/dev/null | openssl x509 -noout -serial -dates
```

`--force-renewal` renews now, due or not. Useful after a key compromise; otherwise avoid it against Let's Encrypt production, which rate-limits duplicate certificates.

### Monitoring expiry from outside

Renewal can fail silently for weeks. Check the **served** certificate, not the file:

```sh
openssl s_client -connect 127.0.0.1:443 -servername www.example.test </dev/null 2>/dev/null \
  | openssl x509 -noout -checkend $((14*24*3600)) || echo "expires within 14 days"
```

(Here every certificate fails that test: they live 10 minutes.)

## Verify

```sh
./verify.sh
```

`verify.sh` forces a renewal, so the serial changes each time you run it.

## Gotchas

- **Renewal reuses the method of the first issuance.** `renewal/<name>.conf` stores authenticator, webroot path, server and hooks. Change them by issuing again with the new options, or with `certbot reconfigure`.
- **A deploy hook that is not executable** is skipped with a warning in the log. `COPY --chmod=755` in the `Dockerfile`; `chmod +x` on a server.
- **Two renewers** (a cron job you added plus the packaged timer, or two containers sharing `/etc/letsencrypt`) collide on Certbot's lock: `Another instance of Certbot is already running.`
- **Containers**: a Certbot container cannot run `nginx -s reload` in another container. Options: one container for both (as here), a shared volume plus a reload loop in the Nginx container, or a server with built-in ACME ([Caddy](../../../caddy/), [Traefik](../../../traefik/)).

## Try next

- Delete the hook, wait for the next renewal, and compare `openssl x509 -noout -serial` of `live/.../cert.pem` with the served certificate.
- Add `renew_before_expiry = 1 day` near the top of `/etc/letsencrypt/renewal/www.example.test.conf`, above `[renewalparams]`. Every certificate is now due at once: watch the loop renew every minute. ([Certbot docs](https://eff-certbot.readthedocs.io/en/stable/using.html#modifying-the-renewal-configuration-file))
- Break port 80 (`nginx -s stop`, then start only the HTTPS server) and watch `certbot renew` fail in `/var/log/letsencrypt/letsencrypt.log`.

## Clean up

```sh
docker compose down -v
```
