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
check "journald uses persistent storage (/var/log/journal)" \
  "$BOX sh -c 'ls -d /var/log/journal/*/'"
check "app.service is active" \
  "$BOX systemctl is-active app"

# An error line is written every 10 s.
for _ in $(seq 1 10); do
  $BOX journalctl -u app -p err --no-pager -o cat 2>/dev/null | grep -q failed && break
  sleep 2
done

check "-p err shows errors" \
  "$BOX journalctl -u app -p err --no-pager -o cat | grep -q 'failed: upstream timed out'"
check "-p err hides info lines" \
  "! $BOX journalctl -u app -p err --no-pager -o cat | grep -q 'handled in'"
check "the priority prefix was removed from the message" \
  "! $BOX journalctl -u app --no-pager -o cat | grep -q '^<[0-9]>'"
check "errors are stored with PRIORITY=3" \
  "$BOX journalctl -u app -p err -o json --no-pager | grep -q '\"PRIORITY\":\"3\"'"
check "SyslogIdentifier=app: journalctl -t app finds the lines" \
  "$BOX journalctl -t app --no-pager -o cat | grep -q 'handled in'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
