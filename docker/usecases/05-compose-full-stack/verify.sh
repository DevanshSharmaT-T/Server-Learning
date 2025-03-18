#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
#
# Note: near the end this script RECREATES the redis container once, to prove
# the counter lives in the named volume and not in the container.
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

# Current counter value from the page ("" if the page is not reachable).
count() {
  curl -fsS "$BASE/" 2>/dev/null | sed -n 's/.*viewed \([0-9]*\) times.*/\1/p'
}

app=$(docker compose ps -q app 2>/dev/null)
redis=$(docker compose ps -q redis 2>/dev/null)

# --- Configuration ------------------------------------------------------------
check ".env exists (copied from .env.example)" \
  "[ -f .env ]"
check "docker compose config is valid" \
  "docker compose config -q"

# --- Containers and health ----------------------------------------------------
for svc in proxy app redis; do
  check "$svc is running" \
    "[ \"\$(docker compose ps --status running -q $svc)\" != '' ]"
done
check "redis healthcheck: healthy" \
  "[ \"\$(docker inspect -f '{{.State.Health.Status}}' $redis)\" = healthy ]"
check "app healthcheck: healthy" \
  "[ \"\$(docker inspect -f '{{.State.Health.Status}}' $app)\" = healthy ]"

# --- Traffic ------------------------------------------------------------------
check "page is served through Nginx on :8080" \
  "curl -fsSI $BASE/ | grep -qi '^server: nginx'"
n1=$(count)
n2=$(count)
check "counter increments on each request ($n1 -> $n2)" \
  "[ -n '$n1' ] && [ -n '$n2' ] && [ '$n2' -eq \$(( $n1 + 1 )) ]"
check "app reads GREETING from the environment" \
  "[ \"\$(docker compose exec -T app printenv GREETING)\" != '' ]"

# --- Exposure -----------------------------------------------------------------
check "app is not published on the host" \
  "[ -n '$app' ] && [ -z \"\$(docker port $app)\" ]"
check "redis is not published on the host" \
  "[ -n '$redis' ] && [ -z \"\$(docker port $redis)\" ]"
check "redis rejects clients without the password" \
  "docker compose exec -T redis env -u REDISCLI_AUTH redis-cli ping | grep -q NOAUTH"

# --- Persistence --------------------------------------------------------------
check "redis /data is the named volume learn-docker-05_redis-data" \
  "[ \"\$(docker inspect -f '{{range .Mounts}}{{if eq .Destination \"/data\"}}{{.Name}}{{end}}{{end}}' $redis)\" = learn-docker-05_redis-data ]"

echo "(recreating the redis container...)"
docker compose up -d --force-recreate --wait redis >/dev/null 2>&1
n3=""
for _ in $(seq 1 10); do
  n3=$(count)
  [ -n "$n3" ] && break
  sleep 1
done
check "counter survived recreating redis ($n2 -> $n3)" \
  "[ -n '$n2' ] && [ -n '$n3' ] && [ '$n3' -gt '$n2' ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
