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

# --- Constraints --------------------------------------------------------------
check "maxmemory is still 8mb (8388608 bytes)" \
  "$R CONFIG GET maxmemory | tail -n1 | grep -qx 8388608"
check "eviction policy evicts from all keys by LRU or LFU" \
  "$R CONFIG GET maxmemory-policy | tail -n1 | grep -Eqx 'allkeys-(lru|lfu)'"

# --- Behaviour ----------------------------------------------------------------
echo "(running the filler: ~20 MB into an 8 MB cache...)"
log=$(mktemp)
docker compose run --rm -T filler >"$log" 2>&1
rc=$?
tail -n 2 "$log" | sed 's/^/      /'
check "filler wrote all keys without an OOM error" \
  "[ $rc -eq 0 ] && ! grep -q OOM '$log'"
check "Redis evicted keys to make room (evicted_keys > 0)" \
  "[ \"\$($R INFO stats | tr -d '\r' | sed -n 's/^evicted_keys://p')\" -gt 0 ]"
check "the most recent key is in the cache" \
  "$R EXISTS cache:page:19999 | grep -qx 1"

rm -f "$log"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
