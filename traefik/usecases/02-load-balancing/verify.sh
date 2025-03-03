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

# Print the backend hostname for N requests to a path.
hits() {
  for _ in $(seq "$2"); do
    curl -fsS "$BASE$1" | sed -n 's/^Hostname: //p'
  done
}
# Change what whoami's /health returns on one backend. whoami has no shell,
# so the request is sent from inside the Traefik container (BusyBox wget).
set_health() {
  docker compose exec -T traefik wget -qO- --post-data="$2" "http://$1/health" >/dev/null 2>&1
}
export BASE
export -f hits

check "service app has 3 servers" \
  "[ \"\$(curl -fsS $DASH/api/http/services/app@docker | grep -o 'http://[0-9.]*:80' | sort -u | wc -l)\" -eq 3 ]"
check "round robin hits all 3 backends" \
  "[ \"\$(hits / 6 | sort -u | wc -l)\" -eq 3 ]"
check "sticky: Set-Cookie lb_sticky on first response" \
  "curl -fsS -D - -o /dev/null $BASE/sticky | grep -qi '^set-cookie: lb_sticky='"
check "sticky: same cookie, same backend for 6 requests" \
  "jar=\$(mktemp) && curl -fsS -c \$jar -o /dev/null $BASE/sticky && [ \"\$(for i in 1 2 3 4 5 6; do curl -fsS -b \$jar $BASE/sticky | sed -n 's/^Hostname: //p'; done | sort -u | wc -l)\" -eq 1 ]"

echo "Making app2's /health return 500 (container keeps running)..."
set_health app2 500
sleep 5
check "health check: app2 taken out of rotation" \
  "! hits / 9 | grep -q '^app2\$'"
check "health check: all requests still succeed" \
  "for i in 1 2 3 4 5 6; do curl -fsS $BASE/ >/dev/null || exit 1; done"
check "health check: API reports app2 DOWN" \
  "curl -fsS $DASH/api/http/services/app@docker | grep -q 'DOWN'"
set_health app2 200
sleep 5
check "health check: app2 back after recovery" \
  "hits / 9 | grep -q '^app2\$'"

echo "Stopping app3 to test Docker discovery..."
docker compose stop app3 >/dev/null 2>&1
sleep 4
check "discovery: app3 removed, requests still succeed" \
  "for i in 1 2 3 4 5 6; do curl -fsS $BASE/ >/dev/null || exit 1; done && ! hits / 6 | grep -q '^app3\$'"
docker compose start app3 >/dev/null 2>&1
sleep 4
check "discovery: app3 back after start" \
  "hits / 9 | grep -q '^app3\$'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
