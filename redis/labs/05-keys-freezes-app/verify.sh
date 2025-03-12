#!/usr/bin/env bash
# Exits 0 when the lab is solved, 1 otherwise.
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

# --- The code -----------------------------------------------------------------
# Any .keys( call or a raw "KEYS" command in app/app.py, ignoring comment lines.
if grep -v '^[[:space:]]*#' app/app.py | grep -Eiq '\.keys\(|["'\'']keys["'\'']'; then
  code_uses_keys=yes
else
  code_uses_keys=no
fi
check "app/app.py no longer calls KEYS" \
  "[ $code_uses_keys = no ]"

# --- The running app ------------------------------------------------------------
check "seed finished: 200000 sessions in sessions:index" \
  "$R SCARD sessions:index | grep -qx 200000"

# Reset the per-command counters, call the endpoint once, then look at which
# commands Redis actually executed. Deterministic, unlike timing.
$R CONFIG RESETSTAT >/dev/null 2>&1
body=$(curl -fsS --max-time 60 "$BASE/sessions/count" 2>/dev/null)
echo "      /sessions/count -> ${body:-<no answer>}"
check "/sessions/count returns 200000" \
  "echo '$body' | grep -Eq '\"active_sessions\": *200000'"
check "the running app sent no KEYS command (INFO commandstats)" \
  "s=\$($R INFO commandstats) && echo \"\$s\" | grep -q '^cmdstat_' && ! echo \"\$s\" | grep -q '^cmdstat_keys:'"
check "/ping answers" \
  "curl -fsS --max-time 5 $BASE/ping | grep -q redis_ping_ms"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
