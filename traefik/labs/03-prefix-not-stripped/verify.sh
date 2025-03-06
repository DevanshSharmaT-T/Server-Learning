#!/usr/bin/env bash
# Exits 0 when the lab is solved, 1 otherwise.
set -u
cd "$(dirname "$0")"

BASE=http://localhost:8080
DASH=http://localhost:8081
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

check "/users-api/users/42 reaches backend as /users/42" \
  "curl -fsS $BASE/users-api/users/42 | grep -q '^GET /users/42 HTTP'"
check "query string preserved" \
  "curl -fsS '$BASE/users-api/users?page=2' | grep -q '^GET /users?page=2 HTTP'"
check "/users-api alone reaches backend as /" \
  "curl -fsS $BASE/users-api | grep -q '^GET / HTTP'"
check "backend told the removed prefix (X-Forwarded-Prefix)" \
  "curl -fsS $BASE/users-api/users | grep -qi '^X-Forwarded-Prefix: /users-api'"
check "router users@docker uses middleware users-strip" \
  "curl -fsS $DASH/api/http/routers/users@docker | grep -q 'users-strip'"
check "other paths still 404" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/other)\" = 404 ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
