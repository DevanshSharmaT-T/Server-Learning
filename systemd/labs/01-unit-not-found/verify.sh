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
check "report.service is found (loaded)" \
  "$BOX systemctl show -p LoadState --value report | grep -qx loaded"
check "the unit file is /etc/systemd/system/report.service" \
  "$BOX systemctl show -p FragmentPath --value report | grep -qx /etc/systemd/system/report.service"
check "report.service is enabled (starts at boot)" \
  "$BOX systemctl is-enabled report | grep -qx enabled"
check "report.service is active right after boot" \
  "$BOX systemctl is-active report"
check "the journal has a report line" \
  "$BOX journalctl -u report --no-pager -o cat | grep -q 'all systems nominal'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
