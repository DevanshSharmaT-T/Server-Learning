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

check "app.localhost returns 200, not 502" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' -H 'Host: app.localhost' $BASE/)\" = 200 ]"
check "response comes from the app" \
  "curl -fsS -H 'Host: app.localhost' $BASE/ | grep -q '^Hostname: app'"
check "Traefik sends traffic to port 9000" \
  "curl -fsS $DASH/api/http/services/app@docker | grep -q ':9000\"'"
check "port set explicitly with a label, not guessed" \
  "docker compose config | grep -q 'loadbalancer.server.port=9000'"
check "app still not published on the host" \
  "[ -z \"\$(docker port \$(docker compose ps -q app))\" ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
