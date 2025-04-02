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
check "backup.timer is enabled" \
  "$BOX systemctl is-enabled backup.timer | grep -qx enabled"
check "backup.timer is active (waiting)" \
  "$BOX systemctl is-active backup.timer"
check "backup.service is static (no [Install], started only by the timer)" \
  "$BOX systemctl is-enabled backup.service | grep -qx static"
check "backup.timer has a next elapse time" \
  "$BOX systemctl list-timers --no-pager backup.timer | grep -q backup.service"

# Every 20 s: 2 runs need at most 40 s plus a few seconds.
for _ in $(seq 1 25); do
  [ "$($BOX journalctl -u backup.service --no-pager -o cat 2>/dev/null | grep -c 'backup written')" -ge 2 ] && break
  sleep 2
done

check "backup.service ran at least 2 times" \
  "[ \"\$($BOX journalctl -u backup.service --no-pager -o cat | grep -c 'backup written')\" -ge 2 ]"
check "archives exist in /var/backups/demo" \
  "$BOX sh -c 'ls /var/backups/demo/etc-*.tar.gz'"
check "the last run succeeded" \
  "$BOX systemctl show -p Result --value backup.service | grep -qx success"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
