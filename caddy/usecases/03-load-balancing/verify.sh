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

# Print the backend hostname for N requests to a path.
hits() {
  for _ in $(seq "$2"); do
    curl -fsS "$BASE$1" | sed -n 's/^Hostname: //p'
  done
}
export BASE
export -f hits

check "round robin hits all 3 backends" \
  "[ \"\$(hits / 6 | sort -u | wc -l)\" -eq 3 ]"
check "weighted: app1 gets most of 10 requests" \
  "[ \"\$(hits /weighted/ 10 | grep -c '^app1\$')\" -ge 5 ]"
check "ip_hash: same client always same backend" \
  "[ \"\$(hits /sticky/ 6 | sort -u | wc -l)\" -eq 1 ]"
check "X-Upstream header present" \
  "curl -sI $BASE/ | grep -qi '^x-upstream: app[123]:80'"
check "admin API lists 3 upstreams" \
  "[ \"\$(docker compose exec -T caddy wget -qO- http://localhost:2019/reverse_proxy/upstreams | grep -o '\"address\"' | wc -l)\" -ge 3 ]"

echo "Stopping app2 to test failover..."
docker compose stop app2 >/dev/null 2>&1
sleep 3   # give the active health check (every 2s) time to notice
check "failover: 6 requests all succeed with app2 down" \
  "for i in 1 2 3 4 5 6; do curl -fsS $BASE/ >/dev/null || exit 1; done"
check "failover: app2 never answers" \
  "! hits / 6 | grep -q '^app2\$'"
docker compose start app2 >/dev/null 2>&1

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
