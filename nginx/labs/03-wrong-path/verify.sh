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

check "/users-api/users/42 reaches backend as /users/42" \
  "curl -fsS $BASE/users-api/users/42 | grep -q '^GET /users/42 HTTP'"
check "query string preserved" \
  "curl -fsS '$BASE/users-api/users?page=2' | grep -q '^GET /users?page=2 HTTP'"
check "backend sees the public Host, not users-api" \
  "curl -fsS $BASE/users-api/ | grep -qi '^Host: localhost'"
check "X-Real-IP still sent" \
  "curl -fsS $BASE/users-api/ | grep -qi '^X-Real-Ip:'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
