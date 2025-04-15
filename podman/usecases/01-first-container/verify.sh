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
check "podman is installed" \
  "$BOX podman --version"
check "no Podman daemon is running" \
  "! $BOX pgrep -x podman"
check "the storage driver is overlay" \
  "$BOX podman info --format '{{.Store.GraphDriverName}}' | grep -qx overlay"
check "a container runs and exits (pulls alpine on the first run)" \
  "$BOX podman run --rm docker.io/library/alpine:3.21 cat /etc/alpine-release | grep -q '^3\.21'"

# A web container of its own, removed again at the end.
$BOX podman rm -f -t 0 verify-web >/dev/null 2>&1
$BOX podman run -d --name verify-web -p 8081:80 docker.io/library/nginx:stable-alpine >/dev/null 2>&1
for _ in $(seq 1 15); do $BOX curl -fs http://127.0.0.1:8081/ >/dev/null 2>&1 && break; sleep 2; done
check "nginx in a container answers on the published port" \
  "$BOX curl -fs http://127.0.0.1:8081/ | grep -q 'Welcome to nginx'"
check "a conmon process watches the container" \
  "$BOX pgrep -x conmon"
check "podman logs shows the nginx access log" \
  "$BOX podman logs verify-web 2>&1 | grep -q 'GET / HTTP'"
$BOX podman rm -f -t 0 verify-web >/dev/null 2>&1

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
