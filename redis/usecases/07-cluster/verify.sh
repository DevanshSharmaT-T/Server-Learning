#!/usr/bin/env bash
# Exits 0 when the usecase works, 1 otherwise.
set -u
cd "$(dirname "$0")"

# All commands run from inside redis-1; -h picks the node to talk to.
X="docker compose exec -T redis-1"
R="$X redis-cli"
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

# cluster-init runs right after the nodes are healthy; give it up to ~40 s.
echo "(waiting for cluster_state:ok...)"
for _ in $(seq 1 40); do
  $R CLUSTER INFO 2>/dev/null | grep -q '^cluster_state:ok' && break
  sleep 1
done

# --- Cluster state ------------------------------------------------------------
check "cluster-init exited with code 0" \
  "docker compose ps -a cluster-init --format '{{.State}} {{.ExitCode}}' | grep -q '^exited 0'"
check "cluster_state:ok" \
  "$R CLUSTER INFO | grep -q '^cluster_state:ok'"
check "all 16384 slots assigned" \
  "$R CLUSTER INFO | grep -q '^cluster_slots_assigned:16384'"
check "6 known nodes" \
  "$R CLUSTER INFO | grep -q '^cluster_known_nodes:6'"
check "3 shards with slots (cluster_size:3)" \
  "$R CLUSTER INFO | grep -q '^cluster_size:3'"
check "3 masters and 3 replicas" \
  "[ \"\$($R CLUSTER NODES | grep -c master)\" -eq 3 ] && [ \"\$($R CLUSTER NODES | grep -c slave)\" -eq 3 ]"

# --- Key routing ----------------------------------------------------------------
check "key 'foo' hashes to slot 12182" \
  "$R CLUSTER KEYSLOT foo | grep -qx 12182"
check "without -c, a node that does not own 'foo' answers MOVED <slot> <hostname>" \
  "for n in 1 2 3 4 5 6; do $R -h redis-\$n GET foo 2>&1; done | grep -q 'MOVED 12182 redis-[1-6]:6379'"

stamp="cluster-$(date +%s)"
check "with -c, SET via redis-1 and GET via redis-4 follow redirects" \
  "$R -c -h redis-1 SET foo '$stamp' | grep -qx OK && $R -c -h redis-4 GET foo | grep -qx '$stamp'"
check "hash tags: {user:42}:profile and {user:42}:cart share a slot" \
  "[ \"\$($R CLUSTER KEYSLOT '{user:42}:profile')\" = \"\$($R CLUSTER KEYSLOT '{user:42}:cart')\" ]"
check "multi-key command across slots fails with CROSSSLOT" \
  "$R -c MSET a 1 b 2 2>&1 | grep -q CROSSSLOT"

# --- Exposure -----------------------------------------------------------------
check "nothing is published on the host" \
  "[ -n \"\$(docker compose ps -q)\" ] && [ -z \"\$(for c in \$(docker compose ps -q); do docker port \$c; done)\" ]"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
