#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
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

check "Host site.localhost routed to the site container" \
  "curl -fsS -H 'Host: site.localhost' $BASE/ | grep -q '^Hostname: site'"
check "localhost/api routed to the api container" \
  "curl -fsS $BASE/api/users | grep -q '^Hostname: api'"
check "path passed unchanged (no stripPrefix in this usecase)" \
  "curl -fsS $BASE/api/users | grep -q '^GET /api/users HTTP'"
check "backend receives the original Host header" \
  "curl -fsS -H 'Host: site.localhost' $BASE/ | grep -qi '^Host: site.localhost'"
check "backend receives X-Forwarded-Proto" \
  "curl -fsS $BASE/api/ | grep -qi '^X-Forwarded-Proto: http'"
check "backend receives X-Real-Ip" \
  "curl -fsS $BASE/api/ | grep -qi '^X-Real-Ip:'"
check "unknown host returns 404 from Traefik" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' -H 'Host: nope.localhost' $BASE/)\" = 404 ]"
check "localhost outside /api returns 404" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/other)\" = 404 ]"
check "dashboard API answers on :8081" \
  "curl -fsS $DASH/api/version | grep -q Version"
check "router site@docker registered" \
  "curl -fsS $DASH/api/http/routers | grep -q '\"site@docker\"'"
check "router api@docker registered" \
  "curl -fsS $DASH/api/http/routers | grep -q '\"api@docker\"'"
check "/ping answers OK" \
  "curl -fsS $DASH/ping | grep -qx OK"
check "backends not published on host" \
  "[ -z \"\$(docker port \$(docker compose ps -q site))\" ] && [ -z \"\$(docker port \$(docker compose ps -q api))\" ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
