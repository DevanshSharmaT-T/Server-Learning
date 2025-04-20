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
# The first boot pulls nginx.
wait_for "$BOX systemctl is-active web" 60 \
  || echo "web.service is not active after 2 minutes"

check "the Quadlet generator converts web.container without errors" \
  "$BOX /usr/libexec/podman/quadlet -dryrun 2>&1 | grep -q -- '---web.service---' \
   && ! $BOX /usr/libexec/podman/quadlet -dryrun 2>&1 | grep -qi 'unsupported key'"
check "web.service exists (generated)" \
  "$BOX systemctl show -p FragmentPath --value web | grep -qx /run/systemd/generator/web.service"
check "web.service started at boot, without a manual start" \
  "$BOX systemctl is-active web && $BOX systemctl show -p Wants --value multi-user.target | grep -qw web.service"
check "the container is called web" \
  "$BOX podman container exists web"
wait_for "$BOX curl -fs http://127.0.0.1:8080/" 15
check "nginx answers on port 8080" \
  "$BOX curl -fs http://127.0.0.1:8080/ | grep -q 'Welcome to nginx'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
