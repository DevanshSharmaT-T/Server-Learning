#!/usr/bin/env bash
# Exits 0 when the lab is solved, 1 otherwise.
set -u
cd "$(dirname "$0")"

BASE=http://localhost:8080
R="docker compose exec -T redis redis-cli"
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

check "app returns 200" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/)\" = 200 ]"
check "app counts visits" \
  "curl -fsS $BASE/ | grep -q '^Visits: [0-9]'"
check "redis still requires a password (NOAUTH without one)" \
  "$R PING 2>&1 | grep -q NOAUTH"
check "redis password is still lab-only-s3cret" \
  "$R -a lab-only-s3cret --no-auth-warning PING | grep -qx PONG"

cid=$(docker compose ps -q redis 2>/dev/null)
check "redis is not published on the host" \
  "[ -n '$cid' ] && [ -z \"\$(docker port $cid)\" ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
