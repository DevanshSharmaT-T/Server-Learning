# Operations

## Issuing

```sh
# Webroot: a web server already serves /var/www/acme on port 80
certbot certonly --webroot -w /var/www/acme -d example.com -d www.example.com

# Nginx plugin: Certbot edits the Nginx config itself
certbot --nginx -d example.com -d www.example.com

# Standalone: Certbot listens on port 80 itself (nothing else may)
certbot certonly --standalone -d example.com

# DNS-01 with a provider plugin (here Cloudflare), for wildcards
certbot certonly --dns-cloudflare --dns-cloudflare-credentials /root/.secrets/cloudflare.ini \
  -d example.com -d '*.example.com'
```

| Option | Use |
| --- | --- |
| `--cert-name <name>` | Directory name under `live/`; pick the certificate for later commands |
| `-m you@example.com` / `--register-unsafely-without-email` | Account contact |
| `--agree-tos -n` | Non-interactive |
| `--key-type ecdsa` / `rsa` | Default is ECDSA |
| `--expand` | Add names to an existing certificate |
| `--test-cert` | Use the Let's Encrypt staging server |
| `--server <url>` | Any other ACME server (Pebble, a private CA) |

`certonly` vs no subcommand: `certonly` never touches the web server config. Without it (`certbot --nginx`), Certbot also installs the certificate and can add a redirect.

## Looking around

```sh
certbot certificates                       # names, expiry, paths
certbot certificates --cert-name example.com
certbot show_account
ls -l /etc/letsencrypt/live/example.com/
less /var/log/letsencrypt/letsencrypt.log  # every ACME request; rotated, see letsencrypt.log.1 ...
```

## Renewing

```sh
certbot renew                              # renews everything that is due
certbot renew --dry-run                    # test renewal against staging, saves nothing
certbot renew --cert-name example.com --force-renewal
systemctl list-timers certbot.timer        # when it runs next
journalctl -u certbot.service              # what it did last time
```

- "Due" in Certbot 4.0: less than 1/3 of the lifetime left (1/2 for certificates of 10 days or less). Before 4.0: 30 days.
- Without a terminal, `certbot renew` sleeps a random time first. `--no-random-sleep-on-renew` turns that off for tests.
- Run `--dry-run` after every change to web server, firewall, or DNS.

## Hooks

| Hook | When | Option | Directory |
| --- | --- | --- | --- |
| pre | Before any renewal attempt | `--pre-hook` | `/etc/letsencrypt/renewal-hooks/pre/` |
| deploy | After each successful issuance/renewal | `--deploy-hook` | `/etc/letsencrypt/renewal-hooks/deploy/` |
| post | After the attempts | `--post-hook` | `/etc/letsencrypt/renewal-hooks/post/` |

Deploy hooks receive `RENEWED_LINEAGE` and `RENEWED_DOMAINS`. Files in the directories must be executable. The usual deploy hook:

```sh
#!/bin/sh
nginx -t -q && systemctl reload nginx
```

## Changing and removing

```sh
certbot reconfigure --cert-name example.com --webroot -w /srv/www    # change renewal options
certbot certonly --cert-name example.com -d example.com -d new.example.com   # change names
certbot delete --cert-name example.com     # removes live/, archive/, renewal/ for it
certbot revoke --cert-name example.com     # tells the CA; then delete and issue anew
```

Before `delete`: remove the certificate from the web server config, or the next reload fails.

## Permissions and backups

- `live/` and `archive/` are readable by root only by default. Services that run as another user (a database, a mail server) need a group or a deploy hook that copies the files with the right owner.
- Back up `/etc/letsencrypt` as a whole (symlinks included: `tar` keeps them). It contains account and private keys.
- Moving to a new server: copy `/etc/letsencrypt`, install Certbot, run `certbot renew --dry-run`.

## Everyday OpenSSL

```sh
openssl x509 -in cert.pem -noout -subject -issuer -dates -ext subjectAltName
openssl x509 -in cert.pem -noout -checkend 2592000          # exit 1 if it expires within 30 days
openssl verify -CAfile root.pem -untrusted chain.pem cert.pem
[ "$(openssl x509 -in cert.pem -noout -pubkey)" = "$(openssl pkey -in key.pem -pubout)" ] && echo "pair ok"
openssl s_client -connect host:443 -servername host -showcerts </dev/null
openssl s_client -connect host:443 -servername host -tls1_2 </dev/null   # test one TLS version
openssl req -in req.csr -noout -text -verify
```

## Monitoring

Watch what the server **sends**, from outside, with enough margin to fix things:

```sh
end=$(openssl s_client -connect example.com:443 -servername example.com </dev/null 2>/dev/null \
      | openssl x509 -noout -enddate | cut -d= -f2)
echo "example.com expires $end"
```

Prometheus' blackbox exporter (`probe_ssl_earliest_cert_expiry`) and most uptime services do the same. Alert at 14 days or earlier; with working automation a certificate should never get there.
