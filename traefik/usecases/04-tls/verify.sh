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
  "[ -s certs/server.crt ] && [ -s certs/server.key ]"
check "HTTP answers with a permanent redirect (301/308)" \
  "curl -s -o /dev/null -w '%{http_code}' http://localhost:8080/page | grep -qE '^30[18]\$'"
check "redirect points to https://localhost:8443, path kept" \
  "curl -sI http://localhost:8080/page | grep -qi '^location: https://localhost:8443/page'"
check "HTTPS works, cert trusted via --cacert" \
  "curl -fsS --cacert certs/server.crt https://localhost:8443/ | grep -q '^Hostname: app'"
check "HTTPS serves our cert, not TRAEFIK DEFAULT CERT" \
  "curl -sv --cacert certs/server.crt https://localhost:8443/ 2>&1 | grep -qi 'subject:.*CN *= *localhost'"
check "HTTPS without trusting cert is rejected" \
  "! curl -fsS https://localhost:8443/"
check "TLS 1.3 negotiated" \
  "curl -sv --cacert certs/server.crt https://localhost:8443/ 2>&1 | grep -q 'TLSv1.3'"
check "HTTP/2 enabled" \
  "curl -sI --http2 --cacert certs/server.crt https://localhost:8443/ | grep -q '^HTTP/2 200'"
check "HSTS header sent (hsts@file middleware)" \
  "curl -sI --cacert certs/server.crt https://localhost:8443/ | grep -qi '^strict-transport-security: max-age=300'"
check "backend told original scheme was https" \
  "curl -fsS --cacert certs/server.crt https://localhost:8443/ | grep -qi '^X-Forwarded-Proto: https'"
check "router app@docker uses middleware hsts@file" \
  "curl -fsS http://localhost:8081/api/http/routers/app@docker | grep -q 'hsts@file'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
