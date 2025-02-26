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

check "haproxy container is running" \
  "[ \"\$(docker compose ps --status running -q haproxy)\" != '' ]"
check "config is valid" \
  "docker compose exec -T haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg"
check "request reaches the app" \
  "curl -fsS $BASE/ | grep -q '^Hostname: app'"
check "app receives X-Forwarded-For (HTTP mode works)" \
  "curl -fsS $BASE/ | grep -qi '^X-Forwarded-For:'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
