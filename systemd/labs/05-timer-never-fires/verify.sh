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
check "cleanup.timer is enabled" \
  "$BOX systemctl is-enabled cleanup.timer | grep -qx enabled"
check "cleanup.timer is active" \
  "$BOX systemctl is-active cleanup.timer"
check "the schedule is every 30 seconds (*:*:00/30)" \
  "$BOX systemctl show -p TimersCalendar --value cleanup.timer | grep -qF '*-*-* *:*:00/30'"

# Every 30 s: 2 runs need at most about 60 s.
for _ in $(seq 1 35); do
  [ "$($BOX journalctl -u cleanup.service --no-pager -o cat 2>/dev/null | grep -c '^cleanup: removed')" -ge 2 ] && break
  sleep 2
done
check "cleanup.service ran at least 2 times" \
  "[ \"\$($BOX journalctl -u cleanup.service --no-pager -o cat | grep -c '^cleanup: removed')\" -ge 2 ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
