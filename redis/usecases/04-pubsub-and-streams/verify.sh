#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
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

# The producer needs ~10 s to send 20 orders. Wait until they are all in the
# stream, the producer has exited, and the consumer group has acknowledged
# every entry (max ~40 s).
echo "(waiting for the producer and consumer...)"
for _ in $(seq 1 40); do
  len=$($R XLEN orders 2>/dev/null || echo 0)
  pending=$($R XPENDING orders billing 2>/dev/null | head -n1)
  state=$(docker compose ps -a producer --format '{{.State}}' 2>/dev/null)
  [ "${len:-0}" -ge 20 ] 2>/dev/null && [ "$pending" = 0 ] && [ "$state" = exited ] && break
  sleep 1
done

check "stream 'orders' has at least 20 entries" \
  "[ \"\$($R XLEN orders)\" -ge 20 ]"
check "stream 'orders' is of type stream" \
  "$R TYPE orders | grep -qx stream"
check "consumer group 'billing' exists" \
  "$R XINFO GROUPS orders | grep -qx billing"
check "no pending (unacknowledged) entries in 'billing'" \
  "$R XPENDING orders billing | head -n1 | grep -qx 0"
check "consumer logged processed orders" \
  "docker compose logs consumer | grep -q 'processed'"
check "producer finished with exit code 0" \
  "docker compose ps -a producer --format '{{.State}} {{.ExitCode}}' | grep -q '^exited 0'"
check "consumer is subscribed to 'notifications'" \
  "[ \"\$($R PUBSUB NUMSUB notifications | tail -n1)\" -ge 1 ]"

cid=$(docker compose ps -q redis 2>/dev/null)
check "redis is not published on the host" \
  "[ -n '$cid' ] && [ -z \"\$(docker port $cid)\" ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
