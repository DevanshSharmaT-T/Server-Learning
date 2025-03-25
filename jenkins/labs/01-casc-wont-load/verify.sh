#!/usr/bin/env bash
# Exits 0 when the lab is solved, 1 otherwise.
set -u
cd "$(dirname "$0")"

BASE=http://localhost:8080
AUTH=admin:admin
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

# Jenkins needs 30-90 s to start. Wait for the login page.
wait_for_jenkins() {
  for _ in $(seq 1 90); do
    [ "$(curl -s -o /dev/null -w '%{http_code}' "$BASE/login")" = 200 ] && return 0
    sleep 2
  done
  return 1
}

# POSTs need a CSRF crumb, and the crumb is bound to the session cookie.
post() {
  local jar crumb rc
  jar=$(mktemp)
  crumb=$(curl -fsS -u "$AUTH" -c "$jar" "$BASE/crumbIssuer/api/json" \
    | sed -n 's/.*"crumb":"\([^"]*\)".*/\1/p')
  curl -fs -o /dev/null -u "$AUTH" -b "$jar" -H "Jenkins-Crumb: $crumb" -X POST "$BASE$1"
  rc=$?
  rm -f "$jar"
  return $rc
}

wait_for_jenkins || echo "Jenkins did not answer on $BASE/login within 3 minutes"

check "Jenkins answers" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/login)\" = 200 ]"
check "admin / admin can log in" \
  "curl -fsS -u $AUTH $BASE/whoAmI/api/json | grep -q '\"authenticated\":true' && curl -fsS -u $AUTH $BASE/whoAmI/api/json | grep -q '\"name\":\"admin\"'"
check "system message is 'Lab 01: Jenkins is configured'" \
  "curl -fsS -u $AUTH '$BASE/api/json?tree=description' | grep -q 'Lab 01: Jenkins is configured'"
check "password still comes from the environment, not hardcoded" \
  "grep -qF 'password: \${JENKINS_ADMIN_PASSWORD}' casc/jenkins.yaml"
check "docker-compose.yml still sets JENKINS_ADMIN_PASSWORD" \
  "grep -q 'JENKINS_ADMIN_PASSWORD: admin' docker-compose.yml"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
