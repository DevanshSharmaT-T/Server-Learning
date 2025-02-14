#!/usr/bin/env bash
# Exits 0 when the lab is solved, 1 otherwise.
set -u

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

check "Nginx returns 200, not 502" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/)\" = 200 ]"
check "response comes from the app" \
  "curl -fsS $BASE/ | grep -q '^Hostname: app'"
check "app is no longer published on the host" \
  "[ -z \"\$(docker port \$(docker compose ps -q app))\" ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
