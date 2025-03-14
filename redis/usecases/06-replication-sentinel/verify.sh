#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
#
# Non-destructive: it does NOT trigger a failover. It asks Sentinel who the
# master is and checks the other node is its replica, so it also passes after
# you have done the failover exercise in the README (with both nodes running).
set -u
cd "$(dirname "$0")"

S="docker compose exec -T sentinel-1 redis-cli -p 26379"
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

# Sentinels discover each other through the master every ~2 s. Wait (max ~30 s)
# until all three agree they could run a failover.
echo "(waiting for the sentinels to find each other...)"
for _ in $(seq 1 30); do
  $S SENTINEL CKQUORUM mymaster 2>/dev/null | grep -q '^OK 3 ' && break
  sleep 1
done

# Who is the master right now? (first line: host, second line: port)
master=$($S SENTINEL GET-MASTER-ADDR-BY-NAME mymaster 2>/dev/null | head -n1)
case "$master" in
  redis-primary) replica=redis-replica ;;
  redis-replica) replica=redis-primary ;;
  *)             replica="" ;;
esac
M="docker compose exec -T $master redis-cli"
RP="docker compose exec -T $replica redis-cli"
echo "(sentinel says the master is: ${master:-unknown})"

# --- Sentinel -----------------------------------------------------------------
check "sentinel reports a master by host name" \
  "[ -n '$replica' ]"
check "3 sentinels, quorum reachable (CKQUORUM)" \
  "$S SENTINEL CKQUORUM mymaster | grep -q '^OK 3 '"
check "sentinel knows the replica ($replica)" \
  "$S SENTINEL REPLICAS mymaster | grep -q '^$replica'"

# --- Replication --------------------------------------------------------------
check "$master has role:master with 1 connected replica" \
  "$M INFO replication | grep -q '^role:master' && $M INFO replication | grep -q '^connected_slaves:1'"
check "$replica has role:slave, link up" \
  "$RP INFO replication | grep -q '^role:slave' && $RP INFO replication | grep -q '^master_link_status:up'"

stamp="repl-$(date +%s)"
$M SET repl:probe "$stamp" >/dev/null 2>&1
for _ in $(seq 1 10); do
  $RP GET repl:probe 2>/dev/null | grep -qx "$stamp" && break
  sleep 0.5
done
check "a write on the master appears on the replica" \
  "$RP GET repl:probe | grep -qx '$stamp'"
check "the replica refuses writes (READONLY)" \
  "$RP SET repl:probe nope 2>&1 | grep -q READONLY"

# --- Exposure -----------------------------------------------------------------
check "nothing is published on the host" \
  "[ -z \"\$(for c in \$(docker compose ps -q); do docker port \$c; done)\" ] && [ -n \"\$(docker compose ps -q)\" ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
