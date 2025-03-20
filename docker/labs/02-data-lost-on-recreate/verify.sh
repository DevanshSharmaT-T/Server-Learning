#!/usr/bin/env bash
# Exits 0 when the lab is solved, 1 otherwise.
#
# Note: this script saves a note, then runs `docker compose down` and
# `docker compose up -d` (WITHOUT -v) to simulate a redeploy, and checks the
# note is still there. Volumes are never deleted by this script.
set -u
cd "$(dirname "$0")"

BASE=http://localhost:8080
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

wait_for_app() {
  for _ in $(seq 1 20); do
    curl -fsS "$BASE/healthz" >/dev/null 2>&1 && return 0
    sleep 1
  done
  return 1
}

check "app container is running" \
  "[ \"\$(docker compose ps --status running -q app)\" != '' ]"
check "something is mounted where the app writes (/var/lib/notes)" \
  "[ -n \"\$(docker inspect -f '{{range .Mounts}}{{if eq .Destination \"/var/lib/notes\"}}{{.Type}}{{end}}{{end}}' \$(docker compose ps -q app))\" ]"

note="verify-$(date +%s)-$RANDOM"
check "a note can be saved" \
  "curl -fsS -X POST --data '$note' $BASE/notes"

echo "(simulating a redeploy: docker compose down && docker compose up -d ...)"
docker compose down >/dev/null 2>&1
docker compose up -d >/dev/null 2>&1
wait_for_app

check "app is back after down/up" \
  "curl -fsS $BASE/healthz"
check "the note survived down/up" \
  "curl -fsS $BASE/notes | grep -qx '$note'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
