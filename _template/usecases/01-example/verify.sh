#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
set -u

pass=0
fail=0

check() {
  local name="$1"; shift
  if "$@" >/dev/null 2>&1; then
    echo "PASS  $name"; pass=$((pass + 1))
  else
    echo "FAIL  $name"; fail=$((fail + 1))
  fi
}

check "responds on :8080" curl -fsS http://localhost:8080/

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
