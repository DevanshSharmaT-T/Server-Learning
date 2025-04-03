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
check "notes-plain.service is active" \
  "$BOX systemctl is-active notes-plain"
check "notes-hardened.service is active" \
  "$BOX systemctl is-active notes-hardened"

probe() { $BOX journalctl -u "$1" --no-pager -o cat | grep -qx "probe $2: $3"; }
export -f probe 2>/dev/null; export BOX
check "plain: can write /etc"         "probe notes-plain 'write /etc' allowed"
check "hardened: cannot write /etc"   "probe notes-hardened 'write /etc' denied"
check "hardened: cannot write /root"  "probe notes-hardened 'write /root' denied"
check "hardened: cannot read /etc/shadow" "probe notes-hardened 'read /etc/shadow' denied"
check "hardened: cannot see PID 1" "probe notes-hardened 'see PID 1' denied"

sleep 6
check "hardened: still writes its own state directory" \
  "$BOX test -s /var/lib/notes-hardened/notes.txt"

score() {
  $BOX systemd-analyze security --no-pager "$1" 2>/dev/null \
    | sed -n 's/.*Overall exposure level for [^:]*: \([0-9.]*\).*/\1/p'
}
plain=$(score notes-plain.service)
hard=$(score notes-hardened.service)
echo "      exposure: plain ${plain:-?}, hardened ${hard:-?} (0 = locked down, 10 = wide open)"
check "hardened exposure score is below 4.0" \
  "awk -v h='$hard' 'BEGIN { exit !(h != \"\" && h + 0 < 4.0) }'"
check "hardened scores better than plain" \
  "awk -v h='$hard' -v p='$plain' 'BEGIN { exit !(h != \"\" && p != \"\" && h + 0 < p + 0) }'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
