#!/usr/bin/env bash
# Exits 0 when the lab is solved, 1 otherwise.
#
# What it does:
#   1. Builds the image from this folder as learn-docker/lab04.
#   2. Checks that test data did not end up in the image.
#   3. Copies the project to a temporary folder, builds it, appends a comment
#      to the copy of app.py there (a "code-only change"), builds again with
#      --progress=plain, and checks that the dependency step (the RUN with
#      `apk add`) was reported as CACHED. Your files are never modified.
#
# Needs BuildKit, the default builder since Docker Engine 23.0.
# While the lab is unsolved this takes a minute: the slow step runs each time.
set -u
cd "$(dirname "$0")"

IMAGE=learn-docker/lab04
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

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# --- 1. Build the real image ---------------------------------------------------
echo "(building $IMAGE ...)"
built=no
docker build -t "$IMAGE" . >"$tmp/build-main.log" 2>&1 && built=yes

check ".dockerignore exists" \
  "[ -f .dockerignore ]"
check "image builds" \
  "[ $built = yes ]"
check "test-data/ is not in the image" \
  "[ $built = yes ] && docker run --rm $IMAGE sh -c 'test -f /app/app.py && ! test -e /app/test-data'"

# --- 2. Cache check: code-only change must not re-run the dependency step ----
mkdir "$tmp/ctx"
# Copy the project, minus the big generated file (not needed for this check).
tar --exclude='big-fixture.bin' -cf - . | (cd "$tmp/ctx" && tar -xf -)

echo "(cache check: build, change app.py, build again ...)"
docker build -t "$IMAGE:verify" "$tmp/ctx" >"$tmp/build-1.log" 2>&1
echo "# cache test $(date +%s) $RANDOM" >> "$tmp/ctx/app.py"
start=$(date +%s)
docker build --progress=plain -t "$IMAGE:verify" "$tmp/ctx" >"$tmp/build-2.log" 2>&1
seconds=$(( $(date +%s) - start ))

# BuildKit plain output: "#8 [4/6] RUN xargs apk add ..." then "#8 CACHED".
step=$(grep -E '^#[0-9]+ \[[^]]*\] RUN .*apk add' "$tmp/build-2.log" | head -n 1 | cut -d' ' -f1)

check "dependency step found in build output (step ${step:-?})" \
  "[ -n '$step' ]"
check "after a code-only change, the dependency step is CACHED (rebuild took ${seconds}s)" \
  "[ -n '$step' ] && grep -q '^$step CACHED' '$tmp/build-2.log'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
