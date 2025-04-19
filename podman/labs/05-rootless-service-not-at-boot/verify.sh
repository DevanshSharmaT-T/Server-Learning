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
# The first boot pulls nginx.
wait_for "$BOX curl -fs http://127.0.0.1:8080/" 60 \
  || echo "nothing answers on port 8080 after 2 minutes"

check "nobody is logged in (no session but alice's lingering manager)" \
  "[ -z \"\$($BOX loginctl list-sessions --no-legend)\" ]"
check "lingering is on for alice" \
  "$BOX loginctl show-user alice -p Linger | grep -qx Linger=yes"
check "alice's user manager runs" \
  "$BOX systemctl is-active user@1000.service"
check "alice's web.service is active" \
  "$ALICE systemctl --user is-active web"
check "web.container is still alice's rootless Quadlet file, not a system unit" \
  "[ \"\$($BOX stat -c %U /home/alice/.config/containers/systemd/web.container)\" = alice ] \
   && ! $BOX systemctl cat web.service"
check "alice's site answers on port 8080" \
  "$BOX curl -fs http://127.0.0.1:8080/ | grep -q \"alice's site\""
check "nginx runs as alice, not as root" \
  "$BOX ps -eo user=,cmd= | grep 'nginx: master' | grep -v grep | grep -q '^alice '"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
