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
# The first boot pulls two images.
wait_for "$BOX systemctl is-active web writer" 90 \
  || echo "web.service and writer.service are not both active after 3 minutes"

check "the Quadlet generator reads all four files without errors" \
  "$BOX /usr/libexec/podman/quadlet -dryrun 2>&1 | grep -q -- '---web.service---' \
   && ! $BOX /usr/libexec/podman/quadlet -dryrun 2>&1 | grep -qi error"
check "web.service is generated into /run/systemd/generator" \
  "$BOX systemctl show -p FragmentPath --value web | grep -qx /run/systemd/generator/web.service"
check "web.service and writer.service are active" \
  "$BOX systemctl is-active web writer"
check "the containers are called web and systemd-writer" \
  "$BOX podman container exists web && $BOX podman container exists systemd-writer"
check "network systemd-app and volume systemd-site exist" \
  "$BOX podman network exists systemd-app && $BOX podman volume exists systemd-site"
check "web.service requires the volume and network services" \
  "$BOX systemctl show -p Requires --value web | grep -q site-volume.service \
   && $BOX systemctl show -p Requires --value web | grep -q app-network.service"
wait_for "$BOX curl -fs http://127.0.0.1:8080/ | grep -q 'hello from Quadlet'" 15
check "nginx serves the page from the writer" \
  "$BOX curl -fs http://127.0.0.1:8080/ | grep -q 'hello from Quadlet'"
check "nginx logs go to the journal of web.service" \
  "$BOX journalctl -u web --no-pager -o cat | grep -q 'GET / HTTP'"

before=$($BOX systemctl show -p NRestarts --value web | tr -d '\r')
$BOX podman kill web >/dev/null 2>&1
sleep 3
wait_for "$BOX systemctl is-active web" 30
check "systemd restarts web.service after the container is killed" \
  "[ \"\$($BOX systemctl show -p NRestarts --value web)\" -gt \"$before\" ] && $BOX systemctl is-active web"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
