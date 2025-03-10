#!/bin/sh
# One-shot job: join the 6 nodes into a cluster (3 masters + 3 replicas).
# Runs in a redis:8-alpine container after all nodes are healthy.
set -eu

# Already done? (e.g. `docker compose up -d` run a second time)
if redis-cli -h redis-1 CLUSTER INFO | grep -q '^cluster_state:ok'; then
  echo "cluster-init: cluster already exists, nothing to do"
  exit 0
fi

# CLUSTER MEET (used by --cluster create) needs IP addresses, not host names,
# so resolve each node's container IP first. Clients will still be redirected
# by host name thanks to cluster-preferred-endpoint-type hostname.
nodes=""
for n in 1 2 3 4 5 6; do
  ip=$(getent hosts "redis-$n" | awk '{ print $1; exit }')
  if [ -z "$ip" ]; then
    echo "cluster-init: cannot resolve redis-$n" >&2
    exit 1
  fi
  nodes="$nodes $ip:6379"
done

echo "cluster-init: creating cluster from$nodes"
# --cluster-replicas 1: one replica per master -> 3 masters, 3 replicas.
# --cluster-yes: accept the proposed slot layout without asking.
# shellcheck disable=SC2086  # $nodes must split into separate arguments
redis-cli --cluster create $nodes --cluster-replicas 1 --cluster-yes

echo "cluster-init: done"
