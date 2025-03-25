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


wait_for_jenkins || echo "Jenkins did not answer on $BASE/login within 3 minutes"

check "crumb issuer still answers (CSRF protection on)" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' -u $AUTH $BASE/crumbIssuer/api/json)\" = 200 ]"
check "jenkins.yaml does not disable CSRF protection" \
  "! grep -qi crumb casc/jenkins.yaml"

NEXT=$(curl -fsS -u "$AUTH" "$BASE/job/release/api/json?tree=nextBuildNumber" 2>/dev/null \
  | sed -n 's/.*"nextBuildNumber":\([0-9]*\).*/\1/p')
check "./trigger.sh exits 0" "./trigger.sh"

RESULT=NONE
if [ -n "$NEXT" ]; then
  for _ in $(seq 1 30); do
    r=$(curl -fsS -u "$AUTH" "$BASE/job/release/$NEXT/api/json?tree=building,result" 2>/dev/null)
    case "$r" in
      *'"building":false'*) RESULT=$(printf '%s' "$r" | sed -n 's/.*"result":"\([A-Z_]*\)".*/\1/p'); break ;;
    esac
    sleep 2
  done
fi
check "./trigger.sh started a release build that succeeded" "[ '$RESULT' = SUCCESS ]"
check "console shows the release message" \
  "curl -fsS -u $AUTH $BASE/job/release/$NEXT/consoleText | grep -q 'Releasing build $NEXT'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
