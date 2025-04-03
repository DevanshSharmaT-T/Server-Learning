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
sleep 3   # a crash loop needs a moment to show
check "worker.service is active" \
  "$BOX systemctl is-active worker"
check "it started on the first attempt (NRestarts=0)" \
  "[ \"\$($BOX systemctl show -p NRestarts --value worker)\" = 0 ]"
check "it loaded its config" \
  "$BOX journalctl -u worker --no-pager -o cat | grep -q 'loaded config /etc/worker/worker.conf: queue=orders'"
check "Restart= is still set (not 'no')" \
  "! $BOX systemctl show -p Restart --value worker | grep -qx no"
check "RestartSec= is at least 1 s" \
  "! $BOX systemctl show -p RestartUSec --value worker | grep -q 'ms$'"   # 100ms is the default

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
