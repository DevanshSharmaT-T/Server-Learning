#!/usr/bin/env bash
# Exits 0 when the setup works, 1 otherwise.
set -u
cd "$(dirname "$0")"

BOX="docker compose exec -T box"
# alice's commands. docker exec opens no login session, so XDG_RUNTIME_DIR is set by hand.
ALICE="docker compose exec -T -u alice -e HOME=/home/alice -e XDG_RUNTIME_DIR=/run/user/1000 box"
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

# Retries a command every 2 s, by default for 60 s.
wait_for() {
  for _ in $(seq 1 "${2:-30}"); do
    bash -c "$1" >/dev/null 2>&1 && return 0
    sleep 2
  done
  return 1
}

# systemd needs a few seconds to boot. "degraded" also means booted.
wait_for "case \$($BOX systemctl is-system-running) in running|degraded) exit 0;; esac; exit 1" \
  || echo "systemd in container box did not finish booting within 60 s"
# The first boot pulls alpine.
wait_for "$ALICE systemctl --user is-active writer" 60 \
  || echo "alice's writer.service is not active after 2 minutes"

check "alice's writer.service is active" \
  "$ALICE systemctl --user is-active writer"
check "the program in the container still runs as uid 1000" \
  "[ \"\$($ALICE podman exec writer id -u | tr -d '\r')\" = 1000 ]"
wait_for "$BOX test -s /home/alice/data/out.log" 10
check "/home/alice/data/out.log exists and grows" \
  "a=\$($BOX stat -c %s /home/alice/data/out.log) && sleep 6 \
   && b=\$($BOX stat -c %s /home/alice/data/out.log) && [ \"\$b\" -gt \"\$a\" ]"
check "out.log belongs to alice, so she can read and delete it" \
  "[ \"\$($BOX stat -c %U /home/alice/data/out.log)\" = alice ]"
check "/home/alice/data still belongs to alice with mode 755" \
  "[ \"\$($BOX stat -c '%U %a' /home/alice/data)\" = 'alice 755' ]"
check "no 'Permission denied' in the writer's latest log lines" \
  "! $BOX journalctl --no-pager -o cat -n 3 _SYSTEMD_USER_UNIT=writer.service | grep -q 'Permission denied'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
