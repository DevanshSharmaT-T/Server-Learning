#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
set -u
cd "$(dirname "$0")"

BASE=http://localhost:8080
IMAGE=learn-docker/03-app:multi
MAX_BYTES=20000000     # 20 MB: the scratch image is a few MB, single-stage is hundreds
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

# Gather values once; the checks below compare them.
user=$(docker image inspect -f '{{.Config.User}}' "$IMAGE" 2>/dev/null)
uid=${user%%:*}
size=$(docker image inspect -f '{{.Size}}' "$IMAGE" 2>/dev/null)
cid=$(docker compose ps -q app 2>/dev/null)

check "app container is running" \
  "[ -n '$cid' ] && [ \"\$(docker inspect -f '{{.State.Running}}' $cid)\" = true ]"
check "app answers on :8080" \
  "curl -fsS $BASE/ | grep -q 'multi-stage Go image'"
check "process runs as a non-root UID (from /whoami)" \
  "curl -fsS $BASE/whoami | grep -Eq '^uid=[1-9][0-9]* '"
check "image sets a non-root USER (got '$user')" \
  "[ -n '$uid' ] && [ '$uid' != 0 ] && [ '$uid' != root ]"
check "final image is smaller than $((MAX_BYTES / 1000000)) MB (got $((${size:-0} / 1000000)) MB)" \
  "[ -n '$size' ] && [ '$size' -lt $MAX_BYTES ]"
check "final image contains no shell" \
  "docker image inspect $IMAGE && ! docker run --rm --entrypoint /bin/sh $IMAGE -c true"

# The first health check runs ~10s after start. Wait up to 30s for "healthy".
check "health check (binary probes itself) reports healthy" \
  "for i in \$(seq 1 15); do
     [ \"\$(docker inspect -f '{{.State.Health.Status}}' $cid)\" = healthy ] && exit 0
     sleep 2
   done; exit 1"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
