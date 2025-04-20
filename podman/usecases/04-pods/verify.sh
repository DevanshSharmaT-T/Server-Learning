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
  $BOX podman kube down /root/kube/blog.yaml >/dev/null 2>&1
  $BOX podman pod rm -f -t 0 verify-pod >/dev/null 2>&1
}

wait_for_boot || echo "systemd in container box did not finish booting within 60 s"
cleanup

check "podman kube play starts the pod from /root/kube/blog.yaml" \
  "$BOX podman kube play /root/kube/blog.yaml"
for _ in $(seq 1 15); do $BOX curl -fs http://127.0.0.1:8080/ 2>/dev/null | grep -q 'written by' && break; sleep 2; done
check "pod blog is running" \
  "$BOX podman pod inspect blog --format '{{.State}}' | grep -qx Running"
check "the pod has three containers: infra, web, writer" \
  "[ \"\$($BOX podman ps --filter pod=blog --format '{{.Names}}' | wc -l)\" -eq 3 ] \
   && $BOX podman ps --filter pod=blog --format '{{.Names}}' | grep -qx blog-web \
   && $BOX podman ps --filter pod=blog --format '{{.Names}}' | grep -qx blog-writer"
check "nginx serves the page the writer container wrote" \
  "$BOX curl -fs http://127.0.0.1:8080/ | grep -q 'written by the writer container'"
check "the containers share localhost" \
  "$BOX podman exec blog-writer wget -qO- http://127.0.0.1/ | grep -q 'written by'"

$BOX podman pod create --name verify-pod -p 8090:80 >/dev/null 2>&1
check "a container in a pod cannot publish its own port" \
  "$BOX podman create --pod verify-pod -p 8091:80 docker.io/library/nginx:stable-alpine 2>&1 \
   | grep -q 'must be defined when the pod is created'"
check "podman kube generate turns the running pod back into Kubernetes YAML" \
  "$BOX podman kube generate blog | grep -q '^kind: Pod'"

cleanup
check "podman kube down removes the pod" \
  "! $BOX podman pod exists blog"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
