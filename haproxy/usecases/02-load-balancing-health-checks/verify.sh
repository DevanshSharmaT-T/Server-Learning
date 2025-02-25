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

# Print the backend hostname for N requests to a path.
hits() {
  for _ in $(seq "$2"); do
    curl -fsS "$BASE$1" | sed -n 's/^Hostname: //p' | tr -d '\r'
  done
}

# Same, but keep cookies between requests (for the sticky backend).
sticky_hits() {
  local jar
  jar=$(mktemp)
  for _ in $(seq "$1"); do
    curl -fsS -c "$jar" -b "$jar" "$BASE/sticky/" | sed -n 's/^Hostname: //p' | tr -d '\r'
  done
  rm -f "$jar"
}
export BASE
export -f hits sticky_hits

check "config is valid" \
  "docker compose exec -T haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg"
check "round robin hits all 3 backends" \
  "[ \"\$(hits / 6 | sort -u | wc -l)\" -eq 3 ]"
check "weighted: app1 gets most of 10 requests" \
  "[ \"\$(hits /weighted/ 10 | grep -c '^app1\$')\" -ge 5 ]"
check "leastconn backend answers" \
  "hits /least/ 3 | grep -q '^app'"
check "sticky: SERVERID cookie is set" \
  "curl -sI $BASE/sticky/ | grep -qi '^set-cookie: SERVERID='"
check "sticky: same client always same backend" \
  "[ \"\$(sticky_hits 6 | sort -u | wc -l)\" -eq 1 ]"
check "X-Server response header present" \
  "curl -sI $BASE/ | grep -qi '^x-server: app'"

echo "Stopping app2 to test failover (waiting 10s for health checks)..."
docker compose stop app2 >/dev/null 2>&1
sleep 10
check "health check marked app2 DOWN (see logs)" \
  "docker compose logs --since 30s haproxy | grep -q 'app/app2 is DOWN'"
check "failover: 6 requests all succeed with app2 down" \
  "for i in 1 2 3 4 5 6; do curl -fsS $BASE/ >/dev/null || exit 1; done"
check "failover: app2 never answers" \
  "! hits / 6 | grep -q '^app2\$'"

echo "Starting app2 again (waiting up to 45s for it to rejoin)..."
docker compose start app2 >/dev/null 2>&1
check "app2 back in rotation after restart" \
  "for i in \$(seq 45); do hits / 3 | grep -q '^app2\$' && exit 0; sleep 1; done; exit 1"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
