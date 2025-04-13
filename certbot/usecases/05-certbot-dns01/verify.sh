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


LIVE=/etc/letsencrypt/live/example.test
CURL="curl -fsS --cacert /root/pebble-root.pem --resolve app.example.test:443:127.0.0.1 --resolve api.example.test:443:127.0.0.1 --resolve example.test:443:127.0.0.1"

wait_for "$BOX test -e $LIVE/fullchain.pem" 45 \
  || echo "no certificate after 90 s. See: docker compose logs box"
# Pebble's current root CA. It is new after every Pebble restart.
$BOX sh -c 'curl -fsS --cacert /tls/pebble.crt https://pebble:15000/roots/0 > /root/pebble-root.pem' \
  || echo "could not fetch Pebble's root from its management API"
wait_for "$BOX curl -ks --resolve app.example.test:443:127.0.0.1 https://app.example.test/" 10 \
  || echo "HTTPS did not come up"

check "the certificate was issued by Pebble" \
  "$BOX openssl x509 -in $LIVE/cert.pem -noout -issuer | grep -q Pebble"
check "the certificate is a wildcard for *.example.test" \
  "$BOX openssl x509 -in $LIVE/cert.pem -noout -ext subjectAltName | grep -qF 'DNS:*.example.test'"
check "the renewal config uses the manual authenticator with both hooks" \
  "$BOX grep -q '^authenticator = manual' /etc/letsencrypt/renewal/example.test.conf && $BOX grep -q 'dns-auth.sh' /etc/letsencrypt/renewal/example.test.conf && $BOX grep -q 'dns-cleanup.sh' /etc/letsencrypt/renewal/example.test.conf"
check "the auth hook set the TXT record at _acme-challenge.example.test." \
  "$BOX grep -q 'set-txt _acme-challenge.example.test. ' /var/log/dns-hooks.log"
check "the cleanup hook removed it again" \
  "$BOX grep -q 'clear-txt _acme-challenge.example.test.' /var/log/dns-hooks.log"
check "app.example.test is served with the wildcard certificate" \
  "$BOX $CURL https://app.example.test/ | grep -q 'hello from app.example.test'"
check "api.example.test is served with the same certificate" \
  "$BOX $CURL https://api.example.test/ | grep -q 'hello from api.example.test'"
check "the bare example.test is not covered by *.example.test" \
  "! $BOX $CURL https://example.test/"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
