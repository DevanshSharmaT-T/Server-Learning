#!/usr/bin/env bash
# Exits 0 when the lab is solved, 1 otherwise.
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

# --- Constraints: persistence and its safety net stay on ----------------------
check "RDB snapshots are still enabled (save rules set)" \
  "[ -n \"\$($R CONFIG GET save | tail -n1)\" ]"
check "stop-writes-on-bgsave-error is still yes" \
  "$R CONFIG GET stop-writes-on-bgsave-error | tail -n1 | grep -qx yes"

# --- Snapshot works -----------------------------------------------------------
echo "(running BGSAVE...)"
$R BGSAVE >/dev/null 2>&1
sleep 1
for _ in $(seq 1 15); do
  $R INFO persistence 2>/dev/null | grep -q '^rdb_bgsave_in_progress:0' && break
  sleep 1
done
check "last BGSAVE succeeded (rdb_last_bgsave_status:ok)" \
  "$R INFO persistence | grep -q '^rdb_last_bgsave_status:ok'"
check "writes are accepted (no MISCONF)" \
  "$R SET lab:probe ok | grep -qx OK"

# --- The snapshot lands somewhere that survives the container -----------------
cid=$(docker compose ps -q redis 2>/dev/null)
dir=$($R CONFIG GET dir 2>/dev/null | tail -n1)
rw=$(docker inspect -f "{{range .Mounts}}{{if eq .Destination \"$dir\"}}{{.RW}}{{end}}{{end}}" "$cid" 2>/dev/null)
check "Redis 'dir' (${dir:-?}) is a writable volume or bind mount" \
  "[ '$rw' = true ]"
check "dump.rdb exists in '${dir:-?}'" \
  "docker compose exec -T redis test -f '$dir/dump.rdb'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
