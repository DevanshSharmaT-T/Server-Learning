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

check "/api/users/42 reaches the users API" \
  "curl -fsS $BASE/api/users/42 | grep -q '^Hostname: users-api'"
check "users API receives /users/42" \
  "curl -fsS $BASE/api/users/42 | grep -q '^GET /users/42 HTTP'"
check "query string kept: /users?page=2" \
  "curl -fsS '$BASE/api/users?page=2' | grep -q '^GET /users?page=2 HTTP'"
check "users API receives original Host" \
  "curl -fsS $BASE/api/users | grep -qi '^Host: localhost:8080'"
check "/ still served by the frontend" \
  "curl -fsS $BASE/ | grep -qx frontend"
check "/about still served by the frontend" \
  "curl -fsS $BASE/about | grep -qx frontend"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
