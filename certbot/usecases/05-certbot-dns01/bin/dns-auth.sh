#!/bin/sh
# Certbot --manual-auth-hook for DNS-01: publish the TXT record.
# Certbot runs it once per name, with CERTBOT_DOMAIN and CERTBOT_VALIDATION set.
# On a real server this calls your DNS provider's API, or you use a
# certbot-dns-<provider> plugin instead of a hook.
set -eu
record="_acme-challenge.${CERTBOT_DOMAIN}."
curl -fsS -d "{\"host\":\"$record\",\"value\":\"$CERTBOT_VALIDATION\"}" \
  http://challtestsrv:8055/set-txt
echo "$(date -u +%FT%TZ) set-txt $record $CERTBOT_VALIDATION" >> /var/log/dns-hooks.log
