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

check "config is valid" \
  "docker compose exec -T haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg"
check "/healthz answered by HAProxy" \
  "curl -fsS $BASE/healthz | grep -qx ok"
check "/ reaches backend" \
  "curl -fsS $BASE/ | grep -q '^Hostname: app'"
check "path passed through unchanged" \
  "curl -fsS $BASE/api/users | grep -q '^GET /api/users HTTP'"
check "backend receives X-Forwarded-For" \
  "curl -fsS $BASE/ | grep -qi '^X-Forwarded-For:'"
check "backend receives X-Real-Ip" \
  "curl -fsS $BASE/ | grep -qi '^X-Real-Ip:'"
check "backend receives X-Forwarded-Proto" \
  "curl -fsS $BASE/ | grep -qi '^X-Forwarded-Proto: http'"
check "backend receives original Host (with port)" \
  "curl -fsS $BASE/ | grep -qi '^Host: localhost:8080'"
check "request appears in HAProxy log" \
  "docker compose logs haproxy | grep -q 'web app/app1'"
check "backend not published on host" \
  "[ -z \"\$(docker port \$(docker compose ps -q app))\" ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
