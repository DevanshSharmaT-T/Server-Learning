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
RENEW="certbot renew --no-random-sleep-on-renew"

# Prints the serial number of the certificate Nginx is serving right now.
SERIAL="$BOX sh -c 'openssl s_client -connect 127.0.0.1:443 -servername www.example.test </dev/null 2>/dev/null | openssl x509 -noout -serial'"

wait_for "$BOX test -e $LIVE/fullchain.pem" 45 \
  || echo "no certificate after 90 s. See: docker compose logs box"
$BOX sh -c 'curl -fsS --cacert /tls/pebble.crt https://pebble:15000/roots/0 > /root/pebble-root.pem' \
  || echo "could not fetch Pebble's root from its management API"
wait_for "$BOX curl -ks --resolve www.example.test:443:127.0.0.1 https://www.example.test/" 10 \
  || echo "HTTPS did not come up"

check "the certificate lives less than a day (Pebble profile: 600 s)" \
  "! $BOX openssl x509 -in $LIVE/cert.pem -noout -checkend 86400"
check "the deploy hook is installed and executable" \
  "$BOX test -x /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh"
check "the background renewal loop is running" \
  "$BOX pgrep -f 'sleep 60'"

before_dry=$(bash -c "$SERIAL")
check "renew --dry-run succeeds against Pebble" \
  "$BOX $RENEW --dry-run --server https://pebble:14000/dir"
check "--dry-run saved nothing (served serial unchanged)" \
  "[ -n \"$before_dry\" ] && [ \"\$($SERIAL)\" = \"$before_dry\" ]"

before=$(bash -c "$SERIAL")
hook_lines=$($BOX sh -c 'cat /var/log/deploy-hook.log 2>/dev/null | wc -l')
# The loop may hold Certbot's lock for a moment: try up to 3 times.
renewed=no
for _ in 1 2 3; do
  if $BOX $RENEW --force-renewal >/dev/null 2>&1; then renewed=yes; break; fi
  sleep 5
done
sleep 2   # the hook reloads Nginx; give the workers a moment

check "renew --force-renewal succeeds" \
  "[ $renewed = yes ]"
check "archive/ holds more than one version" \
  "$BOX test -e /etc/letsencrypt/archive/www.example.test/cert2.pem"
check "the deploy hook ran" \
  "[ \"\$($BOX sh -c 'cat /var/log/deploy-hook.log 2>/dev/null | wc -l')\" -gt $hook_lines ]"
check "Nginx serves the new certificate (serial changed, no restart)" \
  "[ -n \"$before\" ] && [ \"\$($SERIAL)\" != \"$before\" ]"
check "the new certificate is trusted via Pebble's root" \
  "$BOX curl -fsS --cacert /root/pebble-root.pem --resolve www.example.test:443:127.0.0.1 https://www.example.test/"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
