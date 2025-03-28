#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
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

# Starts a build of job $1 and waits for it. Sets BUILD_NO and BUILD_RESULT.
run_build() {
  local job="$1" r
  BUILD_RESULT=NONE
  BUILD_NO=$(curl -fsS -u "$AUTH" "$BASE/job/$job/api/json?tree=nextBuildNumber" \
    | sed -n 's/.*"nextBuildNumber":\([0-9]*\).*/\1/p')
  [ -n "$BUILD_NO" ] || return 1
  post "/job/$job/build" || return 1
  for _ in $(seq 1 "${BUILD_TIMEOUT:-90}"); do
    r=$(curl -fsS -u "$AUTH" "$BASE/job/$job/$BUILD_NO/api/json?tree=building,result" 2>/dev/null)
    case "$r" in
      *'"building":false'*)
        BUILD_RESULT=$(printf '%s' "$r" | sed -n 's/.*"result":"\([A-Z_]*\)".*/\1/p')
        return 0 ;;
    esac
    sleep 2
  done
  BUILD_RESULT=TIMEOUT
}

wait_for_jenkins || echo "Jenkins did not answer on $BASE/login within 3 minutes"

check "anonymous users get 403" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/api/json)\" = 403 ]"
check "admin logs in with the password from the environment" \
  "curl -fsS -u $AUTH $BASE/whoAmI/api/json | grep -q '\"name\":\"admin\"' && curl -fsS -u $AUTH $BASE/whoAmI/api/json | grep -q '\"authenticated\":true'"
check "system message comes from jenkins.yaml" \
  "curl -fsS -u $AUTH '$BASE/api/json?tree=description' | grep -q 'Configured by JCasC: usecase 02'"
check "plugins from plugins.txt are installed" \
  "p=\$(curl -fsSg -u $AUTH '$BASE/pluginManager/api/json?depth=1&tree=plugins[shortName]'); echo \"\$p\" | grep -q '\"configuration-as-code\"' && echo \"\$p\" | grep -q '\"job-dsl\"'"
check "job hello-freestyle exists" \
  "curl -fsS -u $AUTH $BASE/job/hello-freestyle/api/json"

run_build hello-freestyle
check "hello-freestyle build succeeds" "[ '$BUILD_RESULT' = SUCCESS ]"
check "console shows the greeting" \
  "curl -fsS -u $AUTH $BASE/job/hello-freestyle/$BUILD_NO/consoleText | grep -q 'Hello from Job DSL'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
