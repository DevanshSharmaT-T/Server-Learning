#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
#
# Note: this script RECREATES the `writer` container once (that is the
# experiment: which data survives?). The named volume and ./hostdata are kept.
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

# Number of lines in a file inside the writer container ("" if unreadable).
lines_in_writer() {
  docker compose exec -T writer sh -c "wc -l < $1" 2>/dev/null | tr -dc '0-9'
}

# --- Part 1: volumes ---------------------------------------------------------
named_before=$(lines_in_writer /named/starts.log)
bind_before=$(lines_in_writer /bind/starts.log)

echo "(recreating the writer container...)"
docker compose up -d --force-recreate writer >/dev/null 2>&1
sleep 2   # give the new container a moment to append its lines

named_after=$(lines_in_writer /named/starts.log)
bind_after=$(lines_in_writer /bind/starts.log)
scratch_after=$(lines_in_writer /scratch/starts.log)

check "named volume kept its data across recreate ($named_before -> $named_after lines)" \
  "[ -n '$named_before' ] && [ -n '$named_after' ] && [ '$named_after' -eq \$(( $named_before + 1 )) ]"
check "bind mount kept its data across recreate ($bind_before -> $bind_after lines)" \
  "[ -n '$bind_before' ] && [ -n '$bind_after' ] && [ '$bind_after' -eq \$(( $bind_before + 1 )) ]"
check "bind-mounted file is visible on the host in ./hostdata" \
  "[ -f hostdata/starts.log ] && [ \$(wc -l < hostdata/starts.log) -eq '$bind_after' ]"
check "container's own filesystem started fresh (1 line, got '$scratch_after')" \
  "[ '$scratch_after' = 1 ]"
check "named volume learn-docker-04_app-data exists" \
  "docker volume inspect learn-docker-04_app-data"
check "writer has no network (network_mode: none)" \
  "[ \"\$(docker inspect -f '{{.HostConfig.NetworkMode}}' \$(docker compose ps -q writer))\" = none ]"

# --- Part 2: networks --------------------------------------------------------
check "host reaches web on :8080 (published port)" \
  "curl -fsS $BASE/ | grep -q 'Welcome to nginx!'"
check "client reaches web by name (both on frontend)" \
  "docker compose exec -T client wget -qO- -T 3 http://web/ | grep -q 'Welcome to nginx!'"
check "web reaches api by name (both on backend)" \
  "docker compose exec -T web wget -qO- -T 3 http://api/ | grep -q '^Hostname: api'"
check "client can NOT reach api (different networks)" \
  "docker compose exec -T client true && ! docker compose exec -T client wget -qO- -T 3 http://api/"
check "api is not published on the host" \
  "[ -z \"\$(docker port \$(docker compose ps -q api))\" ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
