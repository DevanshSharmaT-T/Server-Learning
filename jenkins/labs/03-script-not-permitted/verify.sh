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

# Re-applies casc/ so edits to jobs.groovy and pipelines/ take effect.
reload_casc() {
  post /configuration-as-code/reload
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

reload_casc   # picks up your edits to pipelines/release-notes.Jenkinsfile

run_build release-notes
check "release-notes build succeeds" "[ '$BUILD_RESULT' = SUCCESS ]"
check "console shows 'Releasing version 1.4.2'" \
  "curl -fsS -u $AUTH $BASE/job/release-notes/$BUILD_NO/consoleText | grep -q 'Releasing version 1.4.2'"
check "build description is v1.4.2" \
  "curl -fsS -u $AUTH '$BASE/job/release-notes/$BUILD_NO/api/json?tree=description' | grep -q '\"description\":\"v1.4.2\"'"
check "Jenkinsfile no longer uses new File" \
  "! grep -q 'new File' pipelines/release-notes.Jenkinsfile"
check "the job still runs in the sandbox" \
  "grep -q 'sandbox()' casc/jobs.groovy"
# Only approved signatures count. Pending ones from failed runs are fine.
check "no java.io.File signature was approved" \
  "! docker compose exec -T jenkins sed -n '/<approvedSignatures>/,/<\/approvedSignatures>/p' /var/jenkins_home/scriptApproval.xml 2>/dev/null | grep -q java.io.File"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
