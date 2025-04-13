# Going live with Let's Encrypt

Everything in this section used Pebble. This page is the checklist for a real server with a real domain.

## Before you start

| Need | Check |
| --- | --- |
| A domain you control | You can edit its DNS records |
| DNS pointing at the server | `dig +short A www.example.com` and `dig +short AAAA www.example.com` both show **this** server, or AAAA is absent |
| Port 80 reachable from the internet (HTTP-01) | From another network: `curl -I http://www.example.com/` |
| Or: a DNS provider with an API and a Certbot plugin (DNS-01) | `certbot plugins` after installing it |
| Nginx serving the name on port 80 | `nginx -t`, a `server_name` for every name |
| No CAA record that excludes Let's Encrypt | `dig +short CAA example.com` is empty or contains `letsencrypt.org` |

## What changes compared to Pebble

| Pebble setup here | Real server |
| --- | --- |
| `--server https://pebble:14000/dir` | **Remove it.** The default is Let's Encrypt production. |
| `REQUESTS_CA_BUNDLE=/tls/pebble.crt` | **Remove it.** Let's Encrypt's API has a publicly trusted certificate. |
| `--register-unsafely-without-email` | `-m you@example.com` (account recovery contact) |
| `*.example.test` via Docker DNS | Public DNS records |
| Renewal loop in `start.sh` | The packaged `certbot.timer` (or cron), already installed |
| Pebble's random root | Browsers trust the certificate; nothing to fetch |
| No rate limits | Rate limits per domain and account; see the [Let's Encrypt docs](https://letsencrypt.org/docs/rate-limits/) |

## Step by step

1. **Staging first.** Same command, test certificates, generous limits:

   ```sh
   sudo certbot certonly --webroot -w /var/www/acme -d example.com -d www.example.com \
     -m you@example.com --agree-tos --test-cert
   ```

   Staging certificates are signed by a root browsers do not trust. That is expected.

2. **Delete the staging certificate**, then issue for real:

   ```sh
   sudo certbot delete --cert-name example.com
   sudo certbot certonly --webroot -w /var/www/acme -d example.com -d www.example.com \
     -m you@example.com --agree-tos
   ```

   Or let Certbot edit Nginx: `sudo certbot --nginx -d example.com -d www.example.com`.

3. **Point Nginx at `live/`** (as in [usecase 04](../usecases/04-certbot-http01/)), `sudo nginx -t && sudo systemctl reload nginx`.

4. **Renewal.** The deploy hook from [usecase 06](../usecases/06-renewal/):

   ```sh
   sudo tee /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh >/dev/null <<'EOF'
   #!/bin/sh
   nginx -t -q && systemctl reload nginx
   EOF
   sudo chmod 755 /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh
   sudo certbot renew --dry-run
   systemctl list-timers certbot.timer
   ```

5. **Check from outside**: an online TLS checker such as [SSL Labs](https://www.ssllabs.com/ssltest/), or `openssl s_client` from another machine. Look for the full chain and both names.

6. **Monitoring**: alert when the served certificate expires within 14 days ([Operations](04-operations.md#monitoring)).

## Then

- HSTS once everything is HTTPS: start with a short `max-age` ([usecase 03](../usecases/03-nginx-https/)).
- Internal services that are not on the internet: DNS-01 ([usecase 05](../usecases/05-certbot-dns01/)), or a private CA ([usecase 02](../usecases/02-local-ca/)).
- Let's Encrypt has announced shorter certificate lifetimes over the coming years. Certbot's "renew at 1/3 remaining" rule follows any lifetime, so automation keeps working; hard-coded "renew every 60 days" cron jobs do not.
