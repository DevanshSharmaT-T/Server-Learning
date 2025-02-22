#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
set -u
cd "$(dirname "$0")"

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

ROOT_CERT=/data/caddy/pki/authorities/local/root.crt

# Wait up to 20s for Caddy to serve HTTPS (it creates the CA and the
# certificate on first start).
wait_for_https() {
  for _ in $(seq 20); do
    curl -sk -o /dev/null https://localhost:8443/ && return 0
    sleep 1
  done
  return 1
}

wait_for_https

# Copy Caddy's local root CA out of the container so curl can trust it.
CA=$(mktemp)
trap 'rm -f "$CA"' EXIT
docker compose exec -T caddy cat "$ROOT_CERT" > "$CA" 2>/dev/null

check "local root CA exported" \
  "grep -q 'BEGIN CERTIFICATE' '$CA'"
check "HTTP redirects to HTTPS with 308" \
  "curl -sI http://localhost:8080/page | grep -q '^HTTP/1.1 308'"
check "redirect keeps path and points at :8443" \
  "curl -sI http://localhost:8080/page | grep -qi '^location: https://localhost:8443/page'"
check "HTTPS works, cert trusted via --cacert" \
  "curl -fsS --cacert '$CA' https://localhost:8443/ | grep -q '^Hostname: app'"
check "HTTPS without trusting the CA is rejected" \
  "! curl -fsS https://localhost:8443/"
check "certificate issued by Caddy's local CA" \
  "curl -sv --cacert '$CA' https://localhost:8443/ 2>&1 | grep -i 'issuer:' | grep -q 'Caddy Local Authority'"
check "TLS 1.3 negotiated" \
  "curl -sv --cacert '$CA' https://localhost:8443/ 2>&1 | grep -q 'TLSv1.3'"
check "HTTP/2 enabled" \
  "curl -sI --http2 --cacert '$CA' https://localhost:8443/ | grep -q '^HTTP/2 200'"
check "HSTS header sent" \
  "curl -sI --cacert '$CA' https://localhost:8443/ | grep -qi '^strict-transport-security: max-age=300'"
check "backend told original scheme was https" \
  "curl -fsS --cacert '$CA' https://localhost:8443/ | grep -qi '^X-Forwarded-Proto: https'"

echo "Recreating the caddy container to test the /data volume..."
before=$(docker compose exec -T caddy sha256sum "$ROOT_CERT" 2>/dev/null | cut -d' ' -f1)
docker compose up -d --force-recreate caddy >/dev/null 2>&1
wait_for_https
after=$(docker compose exec -T caddy sha256sum "$ROOT_CERT" 2>/dev/null | cut -d' ' -f1)
check "same root CA after recreate (kept in the caddy_data volume)" \
  "[ -n '$before' ] && [ '$before' = '$after' ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
