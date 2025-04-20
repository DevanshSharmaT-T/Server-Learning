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

cleanup() {
  $BOX podman rm -f -t 0 verify-web verify-web-default >/dev/null 2>&1
  $BOX podman network rm verify-net >/dev/null 2>&1
  $BOX podman volume rm verify-site >/dev/null 2>&1
}

wait_for_boot || echo "systemd in container box did not finish booting within 60 s"
cleanup

ALPINE=docker.io/library/alpine:3.21
NGINX=docker.io/library/nginx:stable-alpine
$BOX podman pull -q $ALPINE >/dev/null 2>&1
$BOX podman pull -q $NGINX >/dev/null 2>&1

check "the default network is called podman and has DNS off" \
  "$BOX podman network inspect podman --format '{{.DNSEnabled}}' | grep -qx false"
check "a new network has DNS on" \
  "$BOX podman network create verify-net \
   && $BOX podman network inspect verify-net --format '{{.DNSEnabled}}' | grep -qx true"
check "a named volume can be created" \
  "$BOX podman volume create verify-site"
check "a container writes into the volume" \
  "$BOX podman run --rm -v verify-site:/site $ALPINE sh -c 'echo hello from a volume > /site/index.html'"
check "the volume's data lives under /var/lib/containers/storage/volumes" \
  "$BOX grep -q 'hello from a volume' /var/lib/containers/storage/volumes/verify-site/_data/index.html"

$BOX podman run -d --name verify-web --network verify-net -v verify-site:/usr/share/nginx/html:ro $NGINX >/dev/null 2>&1
$BOX podman run -d --name verify-web-default $NGINX >/dev/null 2>&1
sleep 2
check "on the new network, containers find each other by name" \
  "$BOX podman run --rm --network verify-net $ALPINE wget -qO- http://verify-web/ | grep -q 'hello from a volume'"
check "on the default network, they do not" \
  "! $BOX podman run --rm $ALPINE wget -qO- -T 3 http://verify-web-default/"
check "aardvark-dns runs for the new network" \
  "$BOX pgrep -f aardvark-dns"
check "netavark has a table in nftables" \
  "$BOX nft list tables | grep -q netavark"

cleanup
echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
