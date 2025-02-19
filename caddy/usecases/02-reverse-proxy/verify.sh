#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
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

check "/healthz answered by Caddy" \
  "curl -fsS $BASE/healthz | grep -qx ok"
check "/api/ reaches backend" \
  "curl -fsS $BASE/api/ | grep -q '^Hostname: app'"
check "/api prefix stripped before backend" \
  "curl -fsS $BASE/api/users | grep -q '^GET /users HTTP'"
check "query string kept" \
  "curl -fsS '$BASE/api/users?page=2' | grep -q '^GET /users?page=2 HTTP'"
check "backend receives original Host" \
  "curl -fsS $BASE/api/ | grep -qi '^Host: localhost:8080'"
check "backend receives X-Real-Ip" \
  "curl -fsS $BASE/api/ | grep -qi '^X-Real-Ip:'"
check "backend receives X-Forwarded-For" \
  "curl -fsS $BASE/api/ | grep -qi '^X-Forwarded-For:'"
check "backend receives X-Forwarded-Proto" \
  "curl -fsS $BASE/api/ | grep -qi '^X-Forwarded-Proto: http'"
check "other paths return 404" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/other)\" = 404 ]"
check "backend not published on host" \
  "[ -z \"\$(docker port \$(docker compose ps -q app))\" ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
