#!/bin/sh
# 1. Nginx on port 80, for the HTTP-01 challenge.
# 2. On first start: Certbot gets a certificate for www.example.test from Pebble.
# 3. A renewal loop in the background, in place of certbot.timer.
# 4. HTTPS on, Nginx in the foreground.
set -u

DOMAIN=www.example.test
ACME_SERVER=https://pebble:14000/dir
LIVE=/etc/letsencrypt/live/$DOMAIN

nginx

echo "waiting for Pebble at $ACME_SERVER"
until curl -fsS -o /dev/null --cacert "$REQUESTS_CA_BUNDLE" "$ACME_SERVER"; do sleep 1; done

if [ ! -e "$LIVE/fullchain.pem" ]; then
  certbot certonly --webroot -w /var/www/acme -d "$DOMAIN" \
    --server "$ACME_SERVER" \
    --agree-tos --register-unsafely-without-email --non-interactive
fi

if [ -e "$LIVE/fullchain.pem" ]; then
  cp /etc/learn/https.conf /etc/nginx/conf.d/https.conf
else
  echo "no certificate for $DOMAIN, HTTPS stays off. Details: /var/log/letsencrypt/letsencrypt.log"
fi

# Stand-in for certbot.timer on a real server: try every 60 s. "renew" only
# renews certificates that are due, so most runs do nothing.
(
  while sleep 60; do
    certbot renew --quiet --no-random-sleep-on-renew
  done
) &

nginx -s quit
while [ -e /run/nginx.pid ]; do sleep 0.2; done
nginx -g 'daemon off;'
echo "nginx exited with status $?. The container stays up so you can look around."
exec sleep infinity
