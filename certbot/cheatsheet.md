# Certbot and TLS Cheatsheet

## This section's containers

```sh
docker compose up -d --build                     # build, start
docker compose exec box bash                     # shell "on the server"
docker compose logs -f box                       # Certbot output on first start
docker compose down -v                           # stop, remove, drop Pebble's volume
```

Inside, for the Certbot setups:

```sh
curl -s --cacert /tls/pebble.crt https://pebble:15000/roots/0 > /root/pebble-root.pem
curl --cacert /root/pebble-root.pem --resolve www.example.test:443:127.0.0.1 https://www.example.test/
```

## Keys

```sh
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out key.pem
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out key.pem
openssl pkey -in key.pem -pubout                 # public half
chmod 600 key.pem
```

## Certificates

```sh
# Self-signed, one command
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -noenc \
  -keyout key.pem -out cert.pem -days 30 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost,IP:127.0.0.1"

# CSR, then sign with a CA
openssl req -new -key key.pem -subj "/CN=www.example.test" -out req.csr
openssl x509 -req -in req.csr -CA ca.crt -CAkey ca.key -CAcreateserial \
  -days 90 -extfile server.ext -out cert.pem
```

## Inspect

```sh
openssl x509 -in cert.pem -noout -text
openssl x509 -in cert.pem -noout -subject -issuer -dates -serial -ext subjectAltName
openssl x509 -in cert.pem -noout -fingerprint -sha256
openssl x509 -in cert.pem -noout -checkend 86400        # exit 1 if it expires within a day
openssl req  -in req.csr  -noout -text -verify
grep -c 'BEGIN CERTIFICATE' fullchain.pem               # how many certificates in a file
```

## Verify

```sh
openssl verify -CAfile root.crt -untrusted intermediate.crt cert.pem
[ "$(openssl x509 -in cert.pem -noout -pubkey)" = "$(openssl pkey -in key.pem -pubout)" ] && echo "pair ok"
```

## Connect

```sh
openssl s_client -connect host:443 -servername host </dev/null
openssl s_client -connect host:443 -servername host -showcerts </dev/null
openssl s_client -connect host:443 -servername host -CAfile root.crt -verify_hostname host </dev/null
openssl s_client -connect host:443 -servername host -tls1_2 </dev/null
curl -v https://host/                                    # TLS details on stderr
curl --cacert root.crt https://host/
curl --resolve host:443:127.0.0.1 https://host/          # name -> IP for one call, SNI kept
```

## Convert

```sh
openssl x509 -in cert.pem -outform DER -out cert.der
openssl x509 -in cert.der -inform DER -out cert.pem
openssl pkcs12 -export -inkey key.pem -in fullchain.pem -out bundle.p12
openssl pkcs12 -in bundle.p12 -noenc -out all.pem
```

## Trust store (Debian)

```sh
cp root.crt /usr/local/share/ca-certificates/my-root.crt   # .crt required
update-ca-certificates
rm /usr/local/share/ca-certificates/my-root.crt && update-ca-certificates --fresh
```

## Certbot: issue

```sh
certbot certonly --webroot -w /var/www/acme -d example.com -d www.example.com
certbot --nginx -d example.com -d www.example.com
certbot certonly --standalone -d example.com
certbot certonly --manual --preferred-challenges dns \
  --manual-auth-hook /path/auth.sh --manual-cleanup-hook /path/cleanup.sh -d '*.example.com'
# common: -m you@example.com --agree-tos -n --cert-name <name> --key-type ecdsa|rsa
# testing: --test-cert (Let's Encrypt staging) | --server <ACME directory URL>
```

## Certbot: manage

```sh
certbot certificates
certbot renew
certbot renew --dry-run
certbot renew --cert-name <name> --force-renewal
certbot renew --no-random-sleep-on-renew        # no random delay without a terminal
certbot reconfigure --cert-name <name> ...
certbot delete --cert-name <name>
certbot revoke --cert-name <name>
systemctl list-timers certbot.timer
less /var/log/letsencrypt/letsencrypt.log
```

## Certbot: files

```
/etc/letsencrypt/live/<name>/fullchain.pem     ssl_certificate
/etc/letsencrypt/live/<name>/privkey.pem       ssl_certificate_key
/etc/letsencrypt/renewal/<name>.conf           how it renews
/etc/letsencrypt/renewal-hooks/deploy/         run after each renewal (chmod +x)
```

## Nginx TLS

```nginx
server {
    listen 443 ssl;
    http2 on;
    server_name www.example.com;
    ssl_certificate     /etc/letsencrypt/live/www.example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/www.example.com/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;
    add_header Strict-Transport-Security "max-age=31536000" always;
}
server {                                   # unknown names: no certificate
    listen 443 ssl default_server;
    ssl_reject_handshake on;
}
server {                                   # HTTP: challenges + redirect
    listen 80 default_server;
    location /.well-known/acme-challenge/ { root /var/www/acme; }
    location / { return 301 https://$host$request_uri; }
}
```

```sh
nginx -t && nginx -s reload
```

## Verify return codes (s_client)

| Code | Meaning |
| --- | --- |
| `0 (ok)` | Trusted, valid, name matches (if `-verify_hostname`) |
| `9` | Not yet valid |
| `10` | Expired |
| `18` | Self-signed |
| `19` | Self-signed in chain: untrusted root |
| `20` | Unable to get local issuer: missing intermediate or root |
| `62` | Hostname mismatch |
