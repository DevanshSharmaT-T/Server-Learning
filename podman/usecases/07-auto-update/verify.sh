#!/usr/bin/env bash
# Exits 0 when the setup works, 1 otherwise. Builds a new app image and updates
# the running service to it, so the page afterwards shows a verify-... version.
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
# The first boot pulls nginx and builds the image.
wait_for "$BOX systemctl is-active app" 90 \
  || echo "app.service is not active after 3 minutes"

check "app-image.service built localhost/app:latest" \
  "$BOX systemctl is-active app-image && $BOX podman image exists localhost/app:latest"
check "app.service is active" \
  "$BOX systemctl is-active app"
check "the container has the auto-update label 'local'" \
  "$BOX podman inspect app --format '{{index .Config.Labels \"io.containers.autoupdate\"}}' | grep -qx local"
wait_for "$BOX curl -fs http://127.0.0.1:8080/ | grep -q 'app version'" 15
check "the app answers on port 8080" \
  "$BOX curl -fs http://127.0.0.1:8080/ | grep -q 'app version'"
check "podman-auto-update.timer is active" \
  "$BOX systemctl is-active podman-auto-update.timer"

version="verify-$(date +%s)"
$BOX sh -c "echo '<h1>app version $version</h1>' > /root/app/index.html"
$BOX podman build -q -t localhost/app:latest /root/app >/dev/null 2>&1
check "after a rebuild, auto-update --dry-run reports the update as pending" \
  "$BOX podman auto-update --dry-run --format '{{.Unit}} {{.Updated}}' | grep -qx 'app.service pending'"
check "podman auto-update restarts app.service" \
  "$BOX podman auto-update --format '{{.Unit}} {{.Updated}}' | grep -qx 'app.service true'"
wait_for "$BOX curl -fs http://127.0.0.1:8080/ | grep -q '$version'" 15
check "the app now serves the new version" \
  "$BOX curl -fs http://127.0.0.1:8080/ | grep -q '$version'"
check "the container runs the newest image" \
  "[ \"\$($BOX podman inspect app --format '{{.Image}}')\" = \"\$($BOX podman image inspect localhost/app:latest --format '{{.Id}}')\" ]"
check "nothing is pending any more" \
  "! $BOX podman auto-update --dry-run --format '{{.Updated}}' | grep -q pending"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
