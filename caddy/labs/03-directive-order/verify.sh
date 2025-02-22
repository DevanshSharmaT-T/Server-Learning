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

check "/healthz answers ok" \
  "curl -fsS $BASE/healthz | grep -qx ok"
check "/api/users returns 200" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/api/users)\" = 200 ]"
check "/api/users reaches the app" \
  "curl -fsS $BASE/api/users | grep -q '^Hostname: app'"
check "app receives the full path /api/users" \
  "curl -fsS $BASE/api/users | grep -q '^GET /api/users HTTP'"
check "unknown path returns 404" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/wp-login.php)\" = 404 ]"
check "unknown path body is 'not found'" \
  "curl -s $BASE/wp-login.php | grep -qx 'not found'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
