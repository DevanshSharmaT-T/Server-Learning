#!/bin/sh
# Certbot --manual-cleanup-hook for DNS-01: remove the TXT record again.
set -eu
record="_acme-challenge.${CERTBOT_DOMAIN}."
curl -fsS -d "{\"host\":\"$record\"}" http://challtestsrv:8055/clear-txt
echo "$(date -u +%FT%TZ) clear-txt $record" >> /var/log/dns-hooks.log
