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

TOKEN_VALUE=$(cat secrets/deploy_token.txt)
LOG=$(mktemp)
trap 'rm -f "$LOG"' EXIT

check "credentials deploy-token and registry-login exist" \
  "c=\$(curl -fsSg -u $AUTH '$BASE/credentials/store/system/domain/_/api/json?tree=credentials[id]'); echo \"\$c\" | grep -q '\"deploy-token\"' && echo \"\$c\" | grep -q '\"registry-login\"'"

run_build credentials-demo
check "credentials-demo build succeeds" "[ '$BUILD_RESULT' = SUCCESS ]"

curl -fsS -u "$AUTH" "$BASE/job/credentials-demo/$BUILD_NO/consoleText" > "$LOG" 2>/dev/null
check "token is masked as ****" \
  "grep -qF 'token is ****' $LOG"
check "token value never appears in the console" \
  "[ -s $LOG ] && ! grep -qF '$TOKEN_VALUE' $LOG"
check "registry password never appears in the console" \
  "[ -s $LOG ] && ! grep -qF 'lab-only-registry-pass' $LOG"
check "registry user ci-bot is printed (usernames are not secret)" \
  "grep -q 'as ci-bot' $LOG"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
