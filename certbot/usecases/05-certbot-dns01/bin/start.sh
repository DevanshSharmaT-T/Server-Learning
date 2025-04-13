#!/bin/sh
# 1. On first start: Certbot gets a wildcard certificate for *.example.test
#    from Pebble over DNS-01. The hooks publish the TXT record in challtestsrv.
# 2. HTTPS on, Nginx in the foreground.
set -u

ACME_SERVER=https://pebble:14000/dir
LIVE=/etc/letsencrypt/live/example.test

echo "waiting for Pebble at $ACME_SERVER"
until curl -fsS -o /dev/null --cacert "$REQUESTS_CA_BUNDLE" "$ACME_SERVER"; do sleep 1; done

if [ ! -e "$LIVE/fullchain.pem" ]; then
  certbot certonly --manual --preferred-challenges dns \
    --manual-auth-hook /usr/local/bin/dns-auth.sh \
    --manual-cleanup-hook /usr/local/bin/dns-cleanup.sh \
    -d '*.example.test' --cert-name example.test \
    --server "$ACME_SERVER" \
    --agree-tos --register-unsafely-without-email --non-interactive
fi

if [ -e "$LIVE/fullchain.pem" ]; then
  cp /etc/learn/https.conf /etc/nginx/conf.d/https.conf
else
  echo "no certificate for *.example.test, HTTPS stays off. Details: /var/log/letsencrypt/letsencrypt.log"
fi

nginx -g 'daemon off;'
echo "nginx exited with status $?. The container stays up so you can look around."
exec sleep infinity
