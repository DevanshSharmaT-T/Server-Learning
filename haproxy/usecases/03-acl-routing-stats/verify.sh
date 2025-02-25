#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
set -u
cd "$(dirname "$0")"

BASE=http://localhost:8080
STATS=http://localhost:8404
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

check "config is valid" \
  "docker compose exec -T haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg"
check "/ goes to web" \
  "curl -fsS $BASE/ | grep -q '^Hostname: web'"
check "/api/users goes to api" \
  "curl -fsS $BASE/api/users | grep -q '^Hostname: api[12]'"
check "/api prefix stripped before backend" \
  "curl -fsS $BASE/api/users | grep -q '^GET /users HTTP'"
check "/apiary is NOT api (goes to web)" \
  "curl -fsS $BASE/apiary | grep -q '^Hostname: web'"
check "Host admin.localhost:8080 goes to admin" \
  "curl -fsS -H 'Host: admin.localhost:8080' $BASE/ | grep -q '^Hostname: admin'"
check "Host admin.localhost (no port) goes to admin" \
  "curl -fsS -H 'Host: admin.localhost' $BASE/ | grep -q '^Hostname: admin'"
check "admin host wins over /api/ path" \
  "curl -fsS -H 'Host: admin.localhost:8080' $BASE/api/users | grep -q '^Hostname: admin'"
check "/internal/ denied with 403" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/internal/secret)\" = 403 ]"
check "X-Backend response header shows backend/server" \
  "curl -sI $BASE/api/ | grep -qi '^x-backend: api/api[12]'"
check "stats page on :8404" \
  "curl -fsS $STATS/stats | grep -qi 'statistics report'"
check "stats CSV lists both api servers UP" \
  "[ \"\$(curl -fsS '$STATS/stats;csv' | grep -E '^api,api[12],' | cut -d, -f18 | grep -c '^UP\$')\" -eq 2 ]"
check "backends not published on host" \
  "for s in web api1 api2 admin; do [ -z \"\$(docker port \$(docker compose ps -q \$s))\" ] || exit 1; done"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
