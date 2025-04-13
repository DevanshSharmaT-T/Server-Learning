#!/bin/sh
# Deploy hook: Certbot runs it after every successful renewal, not when a
# certificate was not due. Nginx reads certificates only at start and reload.
set -eu
echo "$(date -u +%FT%TZ) renewed $RENEWED_LINEAGE ($RENEWED_DOMAINS), reloading nginx" >> /var/log/deploy-hook.log
nginx -t -q && nginx -s reload
