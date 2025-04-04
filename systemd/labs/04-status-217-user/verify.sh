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
check "reporter.service is active" \
  "$BOX systemctl is-active reporter"

pid=$($BOX systemctl show -p MainPID --value reporter 2>/dev/null)
check "it does not run as root" \
  "[ -n '$pid' ] && [ '$pid' != 0 ] && [ \"\$($BOX ps -o user= -p $pid)\" != root ]"
check "the report file is being written" \
  "$BOX test -s /var/lib/reporter/report.log"
check "the report file belongs to the service user, not root" \
  "[ \"\$($BOX stat -L -c %U /var/lib/reporter/report.log)\" != root ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
