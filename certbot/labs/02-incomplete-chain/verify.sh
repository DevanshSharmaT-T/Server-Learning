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


CURL="curl -fsS --cacert /root/ca/root.crt --resolve www.example.test:443:127.0.0.1 --resolve example.test:443:127.0.0.1"
# The certificate chain Nginx sends for www.example.test, as PEM.
SERVED_ALL="$BOX sh -c 'openssl s_client -connect 127.0.0.1:443 -servername www.example.test -showcerts </dev/null 2>/dev/null'"
# The first (server) certificate Nginx sends.
SERVED="$BOX sh -c 'openssl s_client -connect 127.0.0.1:443 -servername www.example.test </dev/null 2>/dev/null'"

wait_for "$BOX curl -ks --resolve www.example.test:443:127.0.0.1 https://www.example.test/" 15 \
  || echo "Nginx in container box does not answer on port 443"

check "Nginx is running" \
  "$BOX pgrep -x nginx"
check "https://www.example.test works, trusting only the root CA" \
  "$BOX $CURL https://www.example.test/ | grep -q 'hello from www.example.test'"
check "https://example.test works, trusting only the root CA" \
  "$BOX $CURL https://example.test/ | grep -q 'hello from example.test'"
check "Nginx sends 2 certificates: server and intermediate" \
  "[ \"\$($SERVED_ALL | grep -c 'BEGIN CERTIFICATE')\" = 2 ]"
check "the root CA is not sent" \
  "! $SERVED_ALL | grep -q 's:.*Learn Root CA'"
check "s_client trusting only the root reports 0 (ok)" \
  "$BOX sh -c 'openssl s_client -connect 127.0.0.1:443 -servername www.example.test -CAfile /root/ca/root.crt </dev/null 2>/dev/null' | grep -q 'Verify return code: 0 (ok)'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
