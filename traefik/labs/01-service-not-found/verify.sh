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

check "shop.localhost returns 200, not 404" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' -H 'Host: shop.localhost' $BASE/)\" = 200 ]"
check "response comes from the shop container" \
  "curl -fsS -H 'Host: shop.localhost' $BASE/ | grep -q '^Hostname: shop'"
check "router shop@docker registered in Traefik" \
  "curl -fsS $DASH/api/http/routers | grep -q '\"shop@docker\"'"
check "exposedbydefault is still false (policy kept)" \
  "docker compose config | grep -q 'exposedbydefault=false'"
check "adminer is NOT routed by Traefik" \
  "! curl -fsS $DASH/api/http/routers | grep -qi 'adminer'"
check "unknown hosts still get 404" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' -H 'Host: nope.localhost' $BASE/)\" = 404 ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
