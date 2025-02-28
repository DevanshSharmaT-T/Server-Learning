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

check "certificate generated" \
  "[ -s certs/server.crt ] && [ -s certs/server.pem ]"
check "server.pem holds certificate and key" \
  "grep -q 'BEGIN CERTIFICATE' certs/server.pem && grep -q 'PRIVATE KEY' certs/server.pem"
check "config is valid" \
  "docker compose exec -T haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg"
check "HTTP redirects to HTTPS with 301" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' http://localhost:8080/page)\" = 301 ]"
check "redirect keeps path and query" \
  "curl -sI 'http://localhost:8080/page?x=1' | grep -qi '^location: https://localhost:8443/page?x=1'"
check "HTTPS works, cert trusted via --cacert" \
  "curl -fsS --cacert certs/server.crt https://localhost:8443/ | grep -q '^Hostname: app'"
check "HTTPS without trusting cert is rejected" \
  "! curl -fsS https://localhost:8443/"
check "TLS 1.3 negotiated" \
  "curl -sv --cacert certs/server.crt https://localhost:8443/ 2>&1 | grep -q 'TLSv1.3'"
check "HTTP/2 enabled" \
  "curl -sI --http2 --cacert certs/server.crt https://localhost:8443/ | grep -q '^HTTP/2 200'"
check "HSTS header sent over HTTPS" \
  "curl -sI --cacert certs/server.crt https://localhost:8443/ | grep -qi '^strict-transport-security:'"
check "backend told original scheme was https" \
  "curl -fsS --cacert certs/server.crt https://localhost:8443/ | grep -qi '^X-Forwarded-Proto: https'"
check "backend receives X-Forwarded-For" \
  "curl -fsS --cacert certs/server.crt https://localhost:8443/ | grep -qi '^X-Forwarded-For:'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
