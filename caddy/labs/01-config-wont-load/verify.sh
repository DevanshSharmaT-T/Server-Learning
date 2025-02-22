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

check "Caddyfile is valid" \
  "docker compose run --rm -T caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile"
check "caddy container is running" \
  "[ \"\$(docker compose ps --status running -q caddy)\" != '' ]"
check "home page served" \
  "curl -fsS $BASE/ | grep -q 'Lab 01 fixed'"
check "missing page returns 404 from handle_errors" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/missing)\" = 404 ] && curl -s $BASE/missing | grep -q '^404 '"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
