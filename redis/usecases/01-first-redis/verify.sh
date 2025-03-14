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

# --- Seed the same small dataset as the README (delete first: re-runnable) ----
$R DEL greeting user:42:profile queue:emails tags:post:1 leaderboard \
  session:abc page:views temp:flash >/dev/null 2>&1
$R SET greeting "hello redis" >/dev/null 2>&1
$R HSET user:42:profile name Ada lang en >/dev/null 2>&1
$R RPUSH queue:emails welcome reset-password newsletter >/dev/null 2>&1
$R SADD tags:post:1 redis cache database >/dev/null 2>&1
$R ZADD leaderboard 100 alice 250 bob 175 carol >/dev/null 2>&1
$R SET session:abc user42 EX 60 >/dev/null 2>&1
$R INCRBY page:views 3 >/dev/null 2>&1
$R SET temp:flash "gone soon" PX 1500 >/dev/null 2>&1

# --- Basics -------------------------------------------------------------------
check "redis answers PING" \
  "$R PING | grep -qx PONG"
check "string: GET greeting" \
  "$R GET greeting | grep -qx 'hello redis'"
check "string used as a counter: INCRBY" \
  "$R GET page:views | grep -qx 3"

# --- One key per data type ----------------------------------------------------
check "user:42:profile is a hash" \
  "$R TYPE user:42:profile | grep -qx hash"
check "hash: HGET user:42:profile name" \
  "$R HGET user:42:profile name | grep -qx Ada"
check "queue:emails is a list with 3 items" \
  "$R TYPE queue:emails | grep -qx list && [ \"\$($R LLEN queue:emails)\" -eq 3 ]"
check "tags:post:1 is a set containing redis" \
  "$R TYPE tags:post:1 | grep -qx set && $R SISMEMBER tags:post:1 redis | grep -qx 1"
check "leaderboard is a sorted set, bob on top" \
  "$R TYPE leaderboard | grep -qx zset && $R ZREVRANGE leaderboard 0 0 | grep -qx bob"

# --- Expiry -------------------------------------------------------------------
check "session:abc has a TTL between 1 and 60 s" \
  "t=\$($R TTL session:abc); [ \"\$t\" -gt 0 ] && [ \"\$t\" -le 60 ]"
check "greeting has no TTL (TTL = -1)" \
  "$R TTL greeting | grep -qx -- -1"
sleep 2
check "temp:flash disappeared after its 1.5 s TTL" \
  "$R EXISTS temp:flash | grep -qx 0"

# --- Exposure -----------------------------------------------------------------
cid=$(docker compose ps -q redis 2>/dev/null)
check "redis is not published on the host" \
  "[ -n '$cid' ] && [ -z \"\$(docker port $cid)\" ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
