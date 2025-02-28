#!/usr/bin/env bash
# Exits 0 when the lab is solved, 1 otherwise.
set -u
cd "$(dirname "$0")"

BASE=http://localhost:8080
STATS='http://localhost:8404/stats;csv'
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

# One line per server of backend "app": <server>,<status>,<last check result>
servers() {
  curl -fsS "$STATS" | grep '^app,app[0-9],' | cut -d, -f2,18,37
}
export STATS
export -f servers

check "HAProxy returns 200, not 503" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/)\" = 200 ]"
check "all 3 servers answer" \
  "[ \"\$(for i in 1 2 3 4 5 6; do curl -fsS $BASE/ | sed -n 's/^Hostname: //p'; done | sort -u | wc -l)\" -eq 3 ]"
check "all 3 servers are UP on the stats page" \
  "[ \"\$(servers | cut -d, -f2 | grep -c '^UP\$')\" -eq 3 ]"
check "HTTP health checks still enabled and passing (L7OK)" \
  "[ \"\$(servers | cut -d, -f3 | grep -c 'L7OK')\" -eq 3 ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
