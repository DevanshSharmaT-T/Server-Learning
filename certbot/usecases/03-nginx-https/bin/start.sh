#!/bin/sh
# Makes the certificates on first start, then runs Nginx in the foreground.
set -u
[ -e /etc/nginx/tls/api.fullchain.pem ] || /usr/local/bin/make-certs.sh

nginx -g 'daemon off;'
echo "nginx exited with status $?. The container stays up so you can look around."
exec sleep infinity
