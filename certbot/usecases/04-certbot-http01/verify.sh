#!/usr/bin/env bash
# Exits 0 when the setup works, 1 otherwise.
set -u
cd "$(dirname "$0")"

BOX="docker compose exec -T box"
pass=0
fail=0

check() {
  local name="$1"; shift
  if bash -c "$*" >/dev/null 2>&1; then
    echo "PASS  $name"; pass=$((pass + 1))
  else
    echo "FAIL  $name"; fail=$((fail + 1))
  fi
}

# Runs a command every 2 s until it succeeds, at most $2 times (default 30).
wait_for() {
  for _ in $(seq 1 "${2:-30}"); do
    bash -c "$1" >/dev/null 2>&1 && return 0
    sleep 2
  done
  return 1
}


LIVE=/etc/letsencrypt/live/www.example.test

wait_for "$BOX test -e $LIVE/fullchain.pem" 45 \
  || echo "no certificate after 90 s. See: docker compose logs box"
# Pebble's current root CA. It is new after every Pebble restart.
$BOX sh -c 'curl -fsS --cacert /tls/pebble.crt https://pebble:15000/roots/0 > /root/pebble-root.pem' \
  || echo "could not fetch Pebble's root from its management API"
wait_for "$BOX curl -ks --resolve www.example.test:443:127.0.0.1 https://www.example.test/" 10 \
  || echo "HTTPS did not come up"

check "Certbot's live/ files exist" \
  "$BOX test -s $LIVE/fullchain.pem -a -s $LIVE/privkey.pem -a -s $LIVE/cert.pem -a -s $LIVE/chain.pem"
check "live/ files are symlinks into archive/" \
  "$BOX readlink $LIVE/fullchain.pem | grep -q '^../../archive/www.example.test/fullchain[0-9]*.pem$'"
check "the certificate was issued by Pebble" \
  "$BOX openssl x509 -in $LIVE/cert.pem -noout -issuer | grep -q Pebble"
check "the certificate names www.example.test" \
  "$BOX openssl x509 -in $LIVE/cert.pem -noout -ext subjectAltName | grep -q 'DNS:www.example.test'"
check "the renewal config remembers Pebble and webroot" \
  "$BOX grep -q '^server = https://pebble:14000/dir' /etc/letsencrypt/renewal/www.example.test.conf && $BOX grep -q '^authenticator = webroot' /etc/letsencrypt/renewal/www.example.test.conf"
check "the challenge path is served on port 80" \
  "$BOX sh -c 'mkdir -p /var/www/acme/.well-known/acme-challenge && echo ping > /var/www/acme/.well-known/acme-challenge/verify-ping' && $BOX curl -fsS -H 'Host: www.example.test' http://127.0.0.1/.well-known/acme-challenge/verify-ping | grep -qx ping"
check "everything else on port 80 redirects to HTTPS" \
  "$BOX curl -sI -H 'Host: www.example.test' http://127.0.0.1/page | grep -qi '^location: https://www.example.test/page'"
check "HTTPS serves the certificate, trusted via Pebble's root" \
  "$BOX curl -fsS --cacert /root/pebble-root.pem --resolve www.example.test:443:127.0.0.1 https://www.example.test/ | grep -q 'certificate by Certbot'"

$BOX rm -f /var/www/acme/.well-known/acme-challenge/verify-ping >/dev/null 2>&1

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
