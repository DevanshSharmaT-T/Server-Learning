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

check "app container is running" \
  "[ \"\$(docker compose ps --status running -q app)\" != '' ]"
check "container is not crash-looping (restart count 0)" \
  "[ \"\$(docker inspect -f '{{.RestartCount}}' \$(docker compose ps -q app))\" = 0 ]"
check "greeting served on :8080" \
  "[ -n \"\$(curl -fsS $BASE/)\" ]"
check "python is PID 1 in the container (receives SIGTERM directly)" \
  "docker compose exec -T app cat /proc/1/cmdline | tr '\0' ' ' | grep -q python"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
