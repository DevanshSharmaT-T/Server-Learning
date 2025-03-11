#!/usr/bin/env bash
# Exits 0 when the lab is solved, 1 otherwise.
#
# Note: this script runs `docker compose down` and `docker compose up -d`
# (never with -v) to simulate a redeploy.
set -u
cd "$(dirname "$0")"

R="docker compose exec -T redis redis-cli"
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

wait_ready() {
  for _ in $(seq 1 30); do
    $R PING 2>/dev/null | grep -q PONG && return 0
    sleep 1
  done
  return 1
}

wait_ready
stamp="order-$(date +%s)"
$R SET lab:last-order "$stamp" >/dev/null 2>&1

check "persistence is enabled (AOF on, or RDB save rules set)" \
  "$R CONFIG GET appendonly | tail -n1 | grep -qx yes || [ -n \"\$($R CONFIG GET save | tail -n1)\" ]"

echo "(redeploying: docker compose down && docker compose up -d ...)"
docker compose down >/dev/null 2>&1
docker compose up -d >/dev/null 2>&1
wait_ready

check "key survived 'docker compose down' + 'up -d'" \
  "$R GET lab:last-order | grep -qx '$stamp'"

cid=$(docker compose ps -q redis 2>/dev/null)
check "/data is a named volume (not anonymous)" \
  "docker inspect -f '{{range .Mounts}}{{if eq .Destination \"/data\"}}{{.Type}} {{.Name}}{{end}}{{end}}' $cid | grep -q '^volume learn-redis-lab02_'"
check "redis is not published on the host" \
  "[ -n '$cid' ] && [ -z \"\$(docker port $cid)\" ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
