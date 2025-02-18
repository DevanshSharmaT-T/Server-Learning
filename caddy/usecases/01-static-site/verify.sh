#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
set -u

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

check "home page returns 200" \
  "curl -fsS $BASE/ | grep -q 'Served by Caddy'"
check "about page returns 200" \
  "curl -fsS $BASE/about.html | grep -q 'About page'"
check "missing page returns 404" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/missing)\" = 404 ]"
check "404 uses custom page" \
  "curl -s $BASE/missing | grep -q 'Custom 404'"
check "404.html not directly reachable" \
  "[ \"\$(curl -s -o /dev/null -w '%{http_code}' $BASE/404.html)\" = 404 ]"
check "CSS served as text/css" \
  "curl -sI $BASE/css/style.css | grep -qi '^content-type: text/css'"
check "CSS has cache header" \
  "curl -sI $BASE/css/style.css | grep -qi '^cache-control: public, max-age=604800'"
check "CSS gzipped when client accepts gzip" \
  "curl -s -H 'Accept-Encoding: gzip' -D - -o /dev/null $BASE/css/style.css | grep -qi '^content-encoding: gzip'"
check "CSS not compressed when client does not ask" \
  "! curl -s -D - -o /dev/null $BASE/css/style.css | grep -qi '^content-encoding:'"
check "Server header says Caddy" \
  "curl -sI $BASE/ | grep -qi '^server: Caddy'"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
