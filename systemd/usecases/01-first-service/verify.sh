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
check "hello.service is loaded from /etc/systemd/system" \
  "$BOX systemctl show -p FragmentPath --value hello | grep -qx /etc/systemd/system/hello.service"
check "hello.service is enabled" \
  "$BOX systemctl is-enabled hello | grep -qx enabled"
check "hello.service is active" \
  "$BOX systemctl is-active hello"
check "the enable symlink exists in multi-user.target.wants" \
  "$BOX test -L /etc/systemd/system/multi-user.target.wants/hello.service"

sleep 6   # at least one line after boot
check "the journal has output from hello.service" \
  "$BOX journalctl -u hello --no-pager | grep -q 'hello from systemd, line'"
check "hello.sh runs in the cgroup of hello.service" \
  "$BOX systemctl status hello --no-pager | grep -q 'hello.sh'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
