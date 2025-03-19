#!/usr/bin/env bash
# Exits 0 when the lab is solved, 1 otherwise.
set -u
cd "$(dirname "$0")"

BASE=http://localhost:8080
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

web=$(docker compose ps -q web 2>/dev/null)
api_url=$(docker compose exec -T web printenv API_URL 2>/dev/null | tr -d '\r')

check "web container is running" \
  "[ \"\$(docker compose ps --status running -q web)\" != '' ]"
check "api container is running" \
  "[ \"\$(docker compose ps --status running -q api)\" != '' ]"
check "web returns 200, not 502" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/)\" = 200 ]"
check "web shows the API's answer (Hostname: api)" \
  "curl -fsS $BASE/ | grep -q '^Hostname: api'"
check "API_URL does not point at localhost (got '$api_url')" \
  "[ -n '$api_url' ] && ! echo '$api_url' | grep -Eq 'localhost|127\.0\.0\.1'"
check "web uses normal Docker networking (no network_mode: host/service)" \
  "[ -n '$web' ] && ! docker inspect -f '{{.HostConfig.NetworkMode}}' $web | grep -Eq '^(host|container:)'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
