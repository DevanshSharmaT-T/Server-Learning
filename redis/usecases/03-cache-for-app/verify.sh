#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
set -u
cd "$(dirname "$0")"

BASE=http://localhost:8080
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

# Start from an empty cache entry so the first request is always a MISS.
$R DEL cache:product:7 >/dev/null 2>&1

check "first request is a cache MISS" \
  "curl -fsS -D - -o /dev/null $BASE/products/7 | grep -qi '^X-Cache: MISS'"
check "second request is a cache HIT" \
  "curl -fsS -D - -o /dev/null $BASE/products/7 | grep -qi '^X-Cache: HIT'"
check "HIT is fast (< 0.5 s, the DB takes 1 s)" \
  "t=\$(curl -fsS -o /dev/null -w '%{time_total}' $BASE/products/7); awk -v t=\"\$t\" 'BEGIN { exit !(t < 0.5) }'"
check "response body is the product JSON" \
  "curl -fsS $BASE/products/7 | grep -q '\"name\": \"Product 7\"'"
check "cached key has a TTL between 1 and 30 s" \
  "t=\$($R TTL cache:product:7); [ \"\$t\" -gt 0 ] && [ \"\$t\" -le 30 ]"
check "invalidate deletes the entry, next request is a MISS" \
  "curl -fsS -X POST $BASE/products/7/invalidate >/dev/null && curl -fsS -D - -o /dev/null $BASE/products/7 | grep -qi '^X-Cache: MISS'"
check "redis eviction policy is allkeys-lru" \
  "$R CONFIG GET maxmemory-policy | tail -n1 | grep -qx allkeys-lru"

cid=$(docker compose ps -q redis 2>/dev/null)
check "redis is not published on the host" \
  "[ -n '$cid' ] && [ -z \"\$(docker port $cid)\" ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
