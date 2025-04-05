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

# Two failed starts, 2 s apart each, then running. Give it up to 20 s.
for _ in $(seq 1 10); do
  [ "$($BOX systemctl show -p NRestarts --value flaky 2>/dev/null)" = 2 ] && break
  sleep 2
done

check "flaky.service is active after its crashes" \
  "$BOX systemctl is-active flaky"
check "systemd restarted it exactly 2 times (NRestarts=2)" \
  "[ \"\$($BOX systemctl show -p NRestarts --value flaky)\" = 2 ]"
check "Restart=on-failure" \
  "$BOX systemctl show -p Restart flaky | grep -qx Restart=on-failure"
check "RestartSec=2s" \
  "$BOX systemctl show -p RestartUSec flaky | grep -qx RestartUSec=2s"
check "start limit: 5 starts in 60 s" \
  "$BOX systemctl show -p StartLimitBurst flaky | grep -qx StartLimitBurst=5 && $BOX systemctl show -p StartLimitIntervalUSec flaky | grep -qx StartLimitIntervalUSec=1min"
check "the journal shows the scheduled restarts" \
  "$BOX journalctl -u flaky --no-pager | grep -q 'Scheduled restart job'"
check "the journal shows stderr of the failed starts" \
  "$BOX journalctl -u flaky --no-pager | grep -q 'cannot reach the database'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
