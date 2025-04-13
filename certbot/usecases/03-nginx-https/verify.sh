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


# curl inside the box: names resolve to 127.0.0.1, the root CA is trusted.
CURL="curl -fsS --cacert /root/ca/root.crt --resolve app.example.test:443:127.0.0.1 --resolve api.example.test:443:127.0.0.1 --resolve other.example.test:443:127.0.0.1"
# Prints the subjectAltName of the certificate Nginx sends for SNI name $1.
san_for() {
  echo "$BOX sh -c 'openssl s_client -connect 127.0.0.1:443 -servername $1 </dev/null 2>/dev/null | openssl x509 -noout -ext subjectAltName'"
}

wait_for "$BOX curl -ks --resolve app.example.test:443:127.0.0.1 https://app.example.test/" \
  || echo "Nginx in container box did not answer within 60 s"

check "HTTP redirects to HTTPS with 301, same host and path" \
  "$BOX curl -sI -H 'Host: app.example.test' http://127.0.0.1/x?y=1 | grep -qi '^location: https://app.example.test/x?y=1'"
check "app.example.test answers with the app site" \
  "$BOX $CURL https://app.example.test/ | grep -q '^app site'"
check "api.example.test answers with the api site" \
  "$BOX $CURL https://api.example.test/ | grep -q '^api site'"
check "SNI app.example.test gets the app certificate" \
  "$(san_for app.example.test) | grep -q 'DNS:app.example.test'"
check "SNI api.example.test gets the api certificate" \
  "$(san_for api.example.test) | grep -q 'DNS:api.example.test'"
check "an unknown name gets no certificate (handshake rejected)" \
  "! $BOX $CURL https://other.example.test/"
check "TLS 1.3 by default" \
  "$BOX $CURL https://app.example.test/ | grep -q 'TLSv1.3'"
check "TLS 1.2 still works" \
  "$BOX $CURL --tls-max 1.2 https://app.example.test/ | grep -q 'TLSv1.2'"
check "HTTP/2 enabled" \
  "$BOX $CURL -I --http2 https://app.example.test/ | grep -q '^HTTP/2 200'"
check "HSTS header sent" \
  "$BOX $CURL -I https://app.example.test/ | grep -qi '^strict-transport-security: max-age=300'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
