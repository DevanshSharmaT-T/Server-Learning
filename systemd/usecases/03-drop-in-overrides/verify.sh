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
check "the vendor unit is in /usr/lib/systemd/system" \
  "$BOX systemctl show -p FragmentPath --value greeter | grep -qx /usr/lib/systemd/system/greeter.service"
check "both drop-ins are loaded" \
  "$BOX systemctl show -p DropInPaths --value greeter | grep -q 10-name.conf && $BOX systemctl show -p DropInPaths --value greeter | grep -q 20-loud.conf"
check "no full copy in /etc/systemd/system" \
  "! $BOX test -e /etc/systemd/system/greeter.service"
check "NAME and INTERVAL come from the drop-in, GREETING from the vendor unit" \
  "$BOX systemctl show -p Environment --value greeter | grep -q 'GREETING=Hello' && $BOX systemctl show -p Environment --value greeter | grep -q 'NAME=ops-team' && $BOX systemctl show -p Environment --value greeter | grep -q 'INTERVAL=2'"
check "ExecStart was replaced, not added" \
  "[ \"\$($BOX systemctl show -p ExecStart --value greeter | grep -c 'path=')\" = 1 ] && $BOX systemctl show -p ExecStart --value greeter | grep -q -- '--loud'"
check "greeter.service is active" \
  "$BOX systemctl is-active greeter"

sleep 3
check "the journal shows the overridden greeting" \
  "$BOX journalctl -u greeter --no-pager -o cat | grep -qx 'HELLO, OPS-TEAM'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
