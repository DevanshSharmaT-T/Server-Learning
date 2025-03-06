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

# stripPrefix
check "stripPrefix: /api/users reaches app as /users" \
  "curl -fsS $BASE/api/users | grep -q '^GET /users HTTP'"
check "stripPrefix: query string preserved" \
  "curl -fsS '$BASE/api/users?page=2' | grep -q '^GET /users?page=2 HTTP'"
check "stripPrefix: app told the removed prefix (X-Forwarded-Prefix)" \
  "curl -fsS $BASE/api/users | grep -qi '^X-Forwarded-Prefix: /api'"

# headers
check "headers: X-Frame-Options DENY on response" \
  "curl -fsS -D - -o /dev/null $BASE/api/ | grep -qi '^x-frame-options: DENY'"
check "headers: X-Content-Type-Options nosniff on response" \
  "curl -fsS -D - -o /dev/null $BASE/api/ | grep -qi '^x-content-type-options: nosniff'"
check "headers: custom response header X-Served-By" \
  "curl -fsS -D - -o /dev/null $BASE/api/ | grep -qi '^x-served-by: traefik'"
check "headers: custom request header reaches app" \
  "curl -fsS $BASE/api/ | grep -qi '^X-Via-Traefik: yes'"

# basicAuth (via the chain)
check "basicAuth: no credentials -> 401" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/admin/)\" = 401 ]"
check "basicAuth: wrong password -> 401" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' -u admin:wrong $BASE/admin/)\" = 401 ]"
check "basicAuth: 401 asks for credentials (WWW-Authenticate)" \
  "curl -s -D - -o /dev/null $BASE/admin/ | grep -qi '^www-authenticate: basic'"
check "chain: admin:secret -> app receives /settings" \
  "curl -fsS -u admin:secret $BASE/admin/settings | grep -q '^GET /settings HTTP'"
check "chain: Authorization header removed before app" \
  "! curl -fsS -u admin:secret $BASE/admin/ | grep -qi '^Authorization:'"
check "chain: app told the user name" \
  "curl -fsS -u admin:secret $BASE/admin/ | grep -qi '^X-Webauth-User: admin'"
check "chain: security headers on admin too" \
  "curl -fsS -D - -o /dev/null -u admin:secret $BASE/admin/ | grep -qi '^x-frame-options: DENY'"

# rateLimit: let the bucket refill, then burst
sleep 2
check "rateLimit: a single request is allowed" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/limited/)\" = 200 ]"
check "rateLimit: burst of 20 requests gets some 429" \
  "for i in \$(seq 20); do curl -s -o /dev/null -w '%{http_code}\n' $BASE/limited/; done | grep -q '^429\$'"
check "rateLimit: other routes not limited" \
  "for i in \$(seq 20); do curl -fsS -o /dev/null $BASE/api/ || exit 1; done"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
