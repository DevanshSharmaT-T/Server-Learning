#!/usr/bin/env bash
# Exits 0 when the lab is solved, 1 otherwise.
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

# Hostname of the app that answered: answered_by <Host header> <path>
answered_by() {
  curl -fsS -H "Host: $1" "$BASE$2" | sed -n 's/^Hostname: //p' | tr -d '\r'
}
export BASE
export -f answered_by

check "/ goes to web" \
  "[ \"\$(answered_by localhost:8080 /)\" = web ]"
check "/api/users goes to api" \
  "[ \"\$(answered_by localhost:8080 /api/users)\" = api ]"
check "/api/admin/users goes to admin" \
  "[ \"\$(answered_by localhost:8080 /api/admin/users)\" = admin ]"
check "Host admin.localhost:8080, / goes to admin" \
  "[ \"\$(answered_by admin.localhost:8080 /)\" = admin ]"
check "Host admin.localhost (no port), / goes to admin" \
  "[ \"\$(answered_by admin.localhost /)\" = admin ]"
check "Host admin.localhost:8080, /api/users goes to admin" \
  "[ \"\$(answered_by admin.localhost:8080 /api/users)\" = admin ]"
check "/apidocs is not the api (goes to web)" \
  "[ \"\$(answered_by localhost:8080 /apidocs)\" = web ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
