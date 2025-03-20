#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
# Expects the image built and the container started as in README.md "Run".
set -u

BASE=http://localhost:8080
IMAGE=learn-docker/02-app
NAME=learn-docker-02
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

check "image $IMAGE exists" \
  "docker image inspect $IMAGE"
check "container $NAME is running" \
  "[ \"\$(docker inspect -f '{{.State.Running}}' $NAME)\" = true ]"
check "app answers on :8080" \
  "curl -fsS $BASE/ | grep -q '^Hello'"
check "/healthz returns ok" \
  "curl -fsS $BASE/healthz | grep -qx ok"
check "app runs as non-root (UID 10001)" \
  "curl -fsS $BASE/ | grep -qx 'user id: 10001'"
check "image metadata sets USER app" \
  "[ \"\$(docker image inspect -f '{{.Config.User}}' $IMAGE)\" = app ]"
check "image runs python in exec form (no sh -c)" \
  "[ \"\$(docker image inspect -f '{{json .Config.Cmd}}' $IMAGE)\" = '[\"python\",\"app.py\"]' ]"
check "app.py is in the image" \
  "docker run --rm $IMAGE test -f /app/app.py"
check ".dockerignore kept verify.sh and README.md out of the image" \
  "docker image inspect $IMAGE && ! docker run --rm $IMAGE sh -c 'test -e /app/verify.sh || test -e /app/README.md'"

# The first health check runs ~10s after start. Wait up to 30s for "healthy".
check "container health check reports healthy" \
  "for i in \$(seq 1 15); do
     [ \"\$(docker inspect -f '{{.State.Health.Status}}' $NAME)\" = healthy ] && exit 0
     sleep 2
   done; exit 1"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
