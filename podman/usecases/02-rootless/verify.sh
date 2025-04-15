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

check "alice has subordinate IDs in /etc/subuid" \
  "$BOX grep -qx 'alice:100000:65536' /etc/subuid"
check "alice's user manager runs (lingering)" \
  "$BOX systemctl is-active user@1000.service"
check "podman runs rootless for alice" \
  "$ALICE podman info --format '{{.Host.Security.Rootless}}' | grep -qx true"
check "alice's user namespace maps 0 to 1000 and 1-65536 to 100000-165535" \
  "$ALICE podman unshare cat /proc/self/uid_map | tr -s ' ' | grep -qx ' *1 100000 65536' \
   && $ALICE podman unshare cat /proc/self/uid_map | tr -s ' ' | grep -qx ' *0 1000 1'"

$ALICE podman rm -f -t 0 verify-web >/dev/null 2>&1
$ALICE podman run -d --name verify-web -p 8080:80 docker.io/library/nginx:stable-alpine >/dev/null 2>&1
for _ in $(seq 1 15); do $BOX curl -fs http://127.0.0.1:8080/ >/dev/null 2>&1 && break; sleep 2; done
check "alice's nginx answers on port 8080" \
  "$BOX curl -fs http://127.0.0.1:8080/ | grep -q 'Welcome to nginx'"
check "the nginx master process runs as alice on the box" \
  "$BOX ps -eo user=,cmd= | grep 'nginx: master' | grep -v grep | grep -q '^alice '"
check "nginx workers (uid 101 in the container) run as uid 100100 on the box" \
  "$BOX ps -eo uid=,cmd= | grep 'nginx: worker' | grep -v grep | grep -q '^ *100100 '"
check "root's podman does not list alice's container" \
  "! $BOX podman ps --format '{{.Names}}' | grep -qx verify-web"
$ALICE podman rm -f -t 0 verify-web >/dev/null 2>&1

check "alice cannot publish port 80" \
  "! $ALICE podman run --rm -p 80:80 docker.io/library/alpine:3.21 true"
check "a file made by root in the container belongs to alice on the box" \
  "$ALICE podman run --rm -v /home/alice/data:/data docker.io/library/alpine:3.21 touch /data/verify-by-root \
   && [ \"\$($BOX stat -c %U /home/alice/data/verify-by-root)\" = alice ]"
check "--userns=keep-id: alice is uid 1000 inside the container too" \
  "[ \"\$($ALICE podman run --rm --userns=keep-id docker.io/library/alpine:3.21 id -u | tr -d '\r')\" = 1000 ]"
$BOX rm -f /home/alice/data/verify-by-root

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
