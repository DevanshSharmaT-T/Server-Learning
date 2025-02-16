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

check "nginx container is running" \
  "[ \"\$(docker compose ps --status running -q nginx)\" != '' ]"
check "home page served" \
  "curl -fsS $BASE/ | grep -q 'Lab 01 fixed'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
