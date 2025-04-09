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


CURL="curl -fsS --resolve www.example.test:443:127.0.0.1"

wait_for "$BOX curl -ks --resolve www.example.test:443:127.0.0.1 https://www.example.test/" \
  || echo "Nginx in container box did not answer within 60 s"

check "root CA is a CA (basicConstraints CA:TRUE)" \
  "$BOX openssl x509 -in /root/ca/root.crt -noout -ext basicConstraints | grep -q 'CA:TRUE'"
check "intermediate is signed by the root" \
  "$BOX openssl verify -CAfile /root/ca/root.crt /root/ca/intermediate.crt"
check "intermediate may not sign further CAs (pathlen:0)" \
  "$BOX openssl x509 -in /root/ca/intermediate.crt -noout -ext basicConstraints | grep -q 'pathlen:0'"
check "server certificate is not a CA" \
  "$BOX openssl x509 -in /root/ca/www.crt -noout -ext basicConstraints | grep -q 'CA:FALSE'"
check "server certificate verifies: root, intermediate, server" \
  "$BOX openssl verify -CAfile /root/ca/root.crt -untrusted /root/ca/intermediate.crt /root/ca/www.crt"
check "server certificate names www.example.test and example.test" \
  "$BOX openssl x509 -in /root/ca/www.crt -noout -ext subjectAltName | grep -q 'DNS:www.example.test, DNS:example.test'"
check "full chain file holds 2 certificates" \
  "[ \"\$($BOX grep -c 'BEGIN CERTIFICATE' /etc/nginx/tls/www.fullchain.pem)\" = 2 ]"
check "Nginx sends 2 certificates (server and intermediate)" \
  "[ \"\$($BOX sh -c 'openssl s_client -connect 127.0.0.1:443 -servername www.example.test -showcerts </dev/null 2>/dev/null' | grep -c 'BEGIN CERTIFICATE')\" = 2 ]"
check "curl trusting only the root CA connects" \
  "$BOX $CURL --cacert /root/ca/root.crt https://www.example.test/ | grep -q 'hello from www.example.test'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
