#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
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

# Jenkins needs 30-90 s to start. Wait for the login page.
wait_for_jenkins() {
  for _ in $(seq 1 90); do
    case "$(curl -s -o /dev/null -w '%{http_code}' "$BASE/login")" in
      200|403) return 0 ;;    # 403 = still locked, waiting for the unlock password
    esac
    sleep 2
  done
  return 1
}

wait_for_jenkins || echo "Jenkins did not answer on $BASE/login within 3 minutes"

# Works before and after the setup wizard: no login needed for these checks.
check "Jenkins answers with an X-Jenkins version header" \
  "curl -sI $BASE/login | grep -qi '^x-jenkins: [0-9]'"
check "config.xml exists in JENKINS_HOME" \
  "docker compose exec -T jenkins test -f /var/jenkins_home/config.xml"

cid=$(docker compose ps -q jenkins 2>/dev/null)
check "/var/jenkins_home is a named volume" \
  "docker inspect -f '{{range .Mounts}}{{.Type}} {{.Destination}}{{println}}{{end}}' $cid | grep -qx 'volume /var/jenkins_home'"
check "only port 8080 is published (no 50000)" \
  "[ -n '$cid' ] && docker port $cid 8080 && [ -z \"\$(docker port $cid 50000 2>/dev/null)\" ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
