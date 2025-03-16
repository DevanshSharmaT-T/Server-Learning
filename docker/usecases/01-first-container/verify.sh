#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
# Checks the state at the end of step 5 in README.md.
set -u

BASE=http://localhost:8080
NAME=learn-docker-01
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

check "container '$NAME' is running" \
  "[ \"\$(docker inspect -f '{{.State.Running}}' $NAME)\" = true ]"
check "container uses nginx:stable-alpine" \
  "[ \"\$(docker inspect -f '{{.Config.Image}}' $NAME)\" = nginx:stable-alpine ]"
check "container port 80 is published on host port 8080" \
  "docker port $NAME 80/tcp | grep -q ':8080\$'"
check "Nginx answers on :8080" \
  "curl -fsS $BASE/ | grep -q 'Welcome to nginx!'"
check "hello.html (created with docker exec) is served" \
  "curl -fsS $BASE/hello.html | grep -q 'Hello from inside the container'"
check "hello.html shows up in docker diff" \
  "docker diff $NAME | grep -q 'hello.html'"
check "docker logs shows access log lines" \
  "docker logs $NAME 2>&1 | grep -q '\"GET / HTTP/1.1\" 200'"
check "docker exec can run commands inside" \
  "docker exec $NAME nginx -v"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
