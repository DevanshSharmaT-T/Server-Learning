#!/usr/bin/env bash
# Exits 0 when the setup works, 1 otherwise.
set -u
cd "$(dirname "$0")"

BOX="docker compose exec -T box"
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

# systemd needs a few seconds to boot. "degraded" also means booted.
wait_for_boot() {
  for _ in $(seq 1 30); do
    case "$($BOX systemctl is-system-running 2>/dev/null)" in
      running|degraded) return 0 ;;
    esac
    sleep 2
  done
  return 1
}

wait_for_boot || echo "systemd in container box did not finish booting within 60 s"

check "systemd is PID 1" \
  "[ \"\$($BOX ps -p 1 -o comm=)\" = systemd ]"
check "api.service is active" \
  "$BOX systemctl is-active api"

pid=$($BOX systemctl show -p MainPID --value api 2>/dev/null | tr -d '\r')
check "it does not run as root (DynamicUser=yes)" \
  "[ \"\$($BOX ps -o user= -p $pid)\" != root ] && [ -n '$pid' ] && [ '$pid' != 0 ]"
check "LISTEN_PORT from the EnvironmentFile is in the process environment" \
  "$BOX cat /proc/$pid/environ | tr '\0' '\n' | grep -qx LISTEN_PORT=8000"
check "the password is not in the process environment" \
  "! $BOX cat /proc/$pid/environ | grep -q demo-only"
check "the password is not in systemctl show" \
  "! $BOX systemctl show api | grep -q demo-only"
check "the credential exists in /run/credentials/api.service" \
  "$BOX test -f /run/credentials/api.service/db-password"
check "the source file is root-only (600 root)" \
  "[ \"\$($BOX stat -c '%a %U' /etc/credstore/db-password)\" = '600 root' ]"
check "the service read the password (journal shows its length only)" \
  "$BOX journalctl -u api --no-pager -o cat | grep -q 'password loaded (29 chars)'"
check "the password never appears in the journal" \
  "! $BOX journalctl -u api --no-pager | grep -q demo-only"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
