#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
set -u
cd "$(dirname "$0")"

CLI="docker compose exec -T redis redis-cli --no-auth-warning"
ANON="docker compose exec -T redis redis-cli"
ADMIN="$CLI --user admin -a admin-lab-only-pw"
APP="$CLI --user app -a app-lab-only-pw"
RO="$CLI --user readonly -a readonly-lab-only-pw"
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

# Error replies are matched on stdout+stderr (2>&1): redis-cli versions differ
# in where they print them.

# --- Authentication -----------------------------------------------------------
check "no credentials: NOAUTH" \
  "$ANON PING 2>&1 | grep -q NOAUTH"
check "wrong password: WRONGPASS" \
  "$CLI --user app -a not-the-password PING 2>&1 | grep -q WRONGPASS"
check "admin can log in (ACL WHOAMI = admin)" \
  "$ADMIN ACL WHOAMI | grep -qx admin"
check "4 users defined (default, admin, app, readonly)" \
  "[ \"\$($ADMIN ACL USERS | wc -l)\" -eq 4 ]"

# --- app user: own keys, read/write, nothing dangerous --------------------------
check "app can SET app:x" \
  "$APP SET app:x hello | grep -qx OK"
check "app can GET app:x" \
  "$APP GET app:x | grep -qx hello"
check "app cannot SET other:x (NOPERM)" \
  "$APP SET other:x nope 2>&1 | grep -q NOPERM"
check "app cannot FLUSHALL (NOPERM)" \
  "$APP FLUSHALL 2>&1 | grep -q NOPERM"
check "app cannot run KEYS (NOPERM)" \
  "$APP KEYS 'app:*' 2>&1 | grep -q NOPERM"
check "app:x still exists after the denied FLUSHALL" \
  "$ADMIN EXISTS app:x | grep -qx 1"

# --- readonly user ------------------------------------------------------------
check "readonly can GET app:x" \
  "$RO GET app:x | grep -qx hello"
check "readonly cannot SET (NOPERM)" \
  "$RO SET app:y 1 2>&1 | grep -q NOPERM"

# --- Exposure -----------------------------------------------------------------
cid=$(docker compose ps -q redis 2>/dev/null)
check "redis is not published on the host" \
  "[ -n '$cid' ] && [ -z \"\$(docker port $cid)\" ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
