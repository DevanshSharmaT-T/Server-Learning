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
wait_for "$BOX systemctl is-active api client" 90 \
  || echo "api.service and client.service are not both active after 3 minutes"

check "api.service and client.service are active" \
  "$BOX systemctl is-active api client"
check "the containers are still called api and client" \
  "$BOX podman container exists api && $BOX podman container exists client"
check "the containers are not on the default network podman" \
  "! $BOX podman inspect api client --format '{{range \$k, \$v := .NetworkSettings.Networks}}{{\$k}} {{end}}' | grep -qw podman"
check "both containers share a network with DNS" \
  "for n in \$($BOX podman inspect api --format '{{range \$k, \$v := .NetworkSettings.Networks}}{{\$k}} {{end}}'); do \
     $BOX podman inspect client --format '{{range \$k, \$v := .NetworkSettings.Networks}}{{\$k}} {{end}}' | grep -qw \$n \
     && $BOX podman network inspect \$n --format '{{.DNSEnabled}}' | grep -qx true && exit 0; \
   done; exit 1"
check "client resolves and reaches http://api/" \
  "$BOX podman exec client wget -q -T 3 -O- http://api/ | grep -q 'Welcome to nginx'"
sleep 6
check "the client's latest log line is 'api ok'" \
  "$BOX journalctl -u client --no-pager -o cat -n 50 | grep -E '^api (ok|unreachable)$' | tail -1 | grep -qx 'api ok'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
