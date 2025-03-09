#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
#
# Note: this script RESTARTS the redis container, then RECREATES it, to prove
# the data is on disk in the named volume.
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

# Wait until Redis answers PONG (it answers LOADING while reading the files).
wait_ready() {
  for _ in $(seq 1 30); do
    $R PING 2>/dev/null | grep -q PONG && return 0
    sleep 1
  done
  return 1
}

wait_ready
stamp="written-at-$(date +%s)"

# --- Configuration ------------------------------------------------------------
check "AOF is enabled (appendonly yes)" \
  "$R CONFIG GET appendonly | tail -n1 | grep -qx yes"
check "RDB save rules are set" \
  "[ -n \"\$($R CONFIG GET save | tail -n1)\" ]"
check "working dir is /data" \
  "$R CONFIG GET dir | tail -n1 | grep -qx /data"

# --- Write, snapshot, check files ---------------------------------------------
$R SET persist:probe "$stamp" >/dev/null 2>&1
$R BGSAVE >/dev/null 2>&1
for _ in $(seq 1 10); do
  $R INFO persistence 2>/dev/null | grep -q '^rdb_bgsave_in_progress:0' && break
  sleep 1
done

check "last BGSAVE succeeded" \
  "$R INFO persistence | grep -q '^rdb_last_bgsave_status:ok'"
check "/data/dump.rdb exists" \
  "docker compose exec -T redis test -f /data/dump.rdb"
check "/data/appendonlydir/ exists" \
  "docker compose exec -T redis test -d /data/appendonlydir"
check "AOF manifest exists" \
  "docker compose exec -T redis test -f /data/appendonlydir/appendonly.aof.manifest"

# --- Survive a restart --------------------------------------------------------
echo "(restarting redis...)"
docker compose restart redis >/dev/null 2>&1
wait_ready
check "key survived 'docker compose restart'" \
  "$R GET persist:probe | grep -qx '$stamp'"

# --- Survive a recreation (new container, same volume) ------------------------
echo "(recreating the redis container...)"
docker compose up -d --force-recreate redis >/dev/null 2>&1
wait_ready
check "key survived container recreation" \
  "$R GET persist:probe | grep -qx '$stamp'"

cid=$(docker compose ps -q redis 2>/dev/null)
check "/data is the named volume learn-redis-02_redis-data" \
  "[ \"\$(docker inspect -f '{{range .Mounts}}{{if eq .Destination \"/data\"}}{{.Name}}{{end}}{{end}}' $cid)\" = learn-redis-02_redis-data ]"
check "redis is not published on the host" \
  "[ -n '$cid' ] && [ -z \"\$(docker port $cid)\" ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
