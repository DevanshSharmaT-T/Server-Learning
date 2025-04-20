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
# The first start pulls nginx.
wait_for "$BOX podman container exists web" 60 \
  || echo "no container web after 2 minutes"

check "web.service is enabled" \
  "$BOX systemctl is-enabled web | grep -qx enabled"
check "web.service is active" \
  "$BOX systemctl is-active web"
check "the container web runs" \
  "$BOX podman inspect web --format '{{.State.Status}}' | grep -qx running"
wait_for "$BOX curl -fs http://127.0.0.1:8080/" 15
check "nginx answers on port 8080" \
  "$BOX curl -fs http://127.0.0.1:8080/ | grep -q 'Welcome to nginx'"
check "the unit names the image in full: docker.io/library/nginx:stable-alpine" \
  "$BOX grep -q 'docker.io/library/nginx:stable-alpine' /etc/systemd/system/web.service"
check "registries.conf is unchanged (no search registries)" \
  "! $BOX grep -Eq '^[[:space:]]*unqualified-search-registries' /etc/containers/registries.conf"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
