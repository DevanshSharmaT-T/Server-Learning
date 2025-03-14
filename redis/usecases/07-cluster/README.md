# 07 — Redis Cluster (optional, heavy)

**Level:** 🔴 Advanced · **Time:** ~45 min

> Optional. Starts 7 containers (~100 MB RAM in total). Most applications never need Cluster: one Redis with a replica (usecase 06) handles a lot. Come here when the data or the write load no longer fits on one machine.

## Goal

Build a 6-node Redis Cluster (3 masters, 3 replicas), see how keys are spread over 16384 hash slots, follow `MOVED` redirects with `redis-cli -c`, and understand what changes for applications (multi-key commands, hash tags).

## Diagram

```
                      slots 0-5460         slots 5461-10922      slots 10923-16383
                     ┌──────────────┐     ┌──────────────┐      ┌──────────────┐
 masters             │   redis-a    │     │   redis-b    │      │   redis-c    │
                     └──────┬───────┘     └──────┬───────┘      └──────┬───────┘
                            │ replication        │                     │
 replicas            ┌──────┴───────┐     ┌──────┴───────┐      ┌──────┴───────┐
                     │   redis-x    │     │   redis-y    │      │   redis-z    │
                     └──────────────┘     └──────────────┘      └──────────────┘
         all 6 nodes gossip on the cluster bus (port 16379) and vote on failovers

 client: SET foo bar ──> any node ──"MOVED 12182 redis-c:6379"──> client retries on redis-c
```

Which of `redis-1` … `redis-6` become masters is decided by `redis-cli --cluster create`; check with `CLUSTER NODES`.

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | `redis-1` … `redis-6` and the one-shot `cluster-init` job |
| `redis.conf` | Shared node config: `cluster-enabled yes`, node timeout, host name endpoints |
| `cluster-init.sh` | Resolves the node IPs and runs `redis-cli --cluster create ... --cluster-replicas 1` once |
| `verify.sh` | Cluster state, slot coverage, node roles, redirects, hash tags, `CROSSSLOT` |

## Run

```sh
docker compose up -d
docker compose logs -f cluster-init       # wait for "cluster-init: done", then Ctrl+C
docker compose exec redis-1 redis-cli CLUSTER INFO | head -7
```

```
cluster_state:ok
cluster_slots_assigned:16384
cluster_slots_ok:16384
cluster_slots_pfail:0
cluster_slots_fail:0
cluster_known_nodes:6
cluster_size:3
```

```sh
docker compose exec redis-1 redis-cli CLUSTER SHARDS
docker compose exec redis-1 redis-cli --cluster check redis-1:6379
```

## Walkthrough

### Hash slots

Every key belongs to one of **16384 slots**: `slot = CRC16(key) mod 16384`. Each master owns a range of slots. To add capacity you add masters and move slots to them (`redis-cli --cluster reshard` / `rebalance`), without downtime.

```sh
docker compose exec redis-1 redis-cli CLUSTER KEYSLOT foo         # 12182
docker compose exec redis-1 redis-cli CLUSTER KEYSLOT user:42     # some other slot
```

### Redirects: `MOVED`

A node does not proxy requests. Ask the wrong one and it tells you where to go:

```sh
docker compose exec redis-1 redis-cli SET foo bar
```

```
(error) MOVED 12182 redis-3:6379
```

(unless `redis-1` happens to own slot 12182). With `-c`, `redis-cli` follows redirects like a cluster-aware client:

```sh
docker compose exec redis-1 redis-cli -c SET foo bar
docker compose exec redis-1 redis-cli -c GET foo
```

Real clients (redis-py's `RedisCluster`, Jedis, Lettuce, ioredis, go-redis) load the slot map once (`CLUSTER SHARDS` / `CLUSTER SLOTS`) and send each command straight to the right node. They only see `MOVED` when slots move.

### Host names instead of IPs

```
cluster-preferred-endpoint-type hostname
--cluster-announce-hostname redis-1
```

By default redirects contain IP addresses. In Docker those change when a container is recreated, and from outside the network they mean nothing. With these two settings (Redis 7+), redirects and `CLUSTER SHARDS` say `redis-3:6379`.

The cluster **bus** between nodes still uses IPs, and `CLUSTER MEET` (used by `--cluster create`) only accepts IPs. That is why `cluster-init.sh` resolves them first with `getent hosts`.

### Multi-key commands and hash tags

A command that touches several keys works only if they are all in the **same slot**:

```sh
docker compose exec redis-1 redis-cli -c MSET a 1 b 2
# (error) CROSSSLOT Keys in request don't hash to the same slot
```

Force keys into the same slot with a **hash tag**: only the part inside `{...}` is hashed.

```sh
docker compose exec redis-1 redis-cli -c MSET '{user:42}:profile' Ada '{user:42}:cart' 3-items   # OK
```

Use hash tags for keys that must be updated together (transactions, Lua scripts, `SINTER`). Do not put everything under one tag: that sends all of it to one node.

### Failover inside the cluster

No Sentinel needed: the masters vote. Stop a master and its replica takes over after `cluster-node-timeout` (5 s here):

```sh
docker compose exec redis-1 redis-cli CLUSTER NODES | grep master     # pick a master, e.g. redis-2
docker compose stop redis-2
sleep 10
docker compose exec redis-1 redis-cli CLUSTER NODES                   # its replica is now master, redis-2 is "fail"
docker compose exec redis-1 redis-cli CLUSTER INFO | grep state       # still ok
docker compose start redis-2                                          # rejoins as a replica
```

If a master **and** its replica are both down, their slots are uncovered and the whole cluster reports `cluster_state:fail` (by default `cluster-require-full-coverage yes`).

## Verify

```sh
./verify.sh
```

## Gotchas

- **Clients must reach every node.** That is why nothing is published here: one published port is useless, because redirects send the client to other nodes. Run cluster clients in the same network, or announce reachable addresses (`cluster-announce-ip` / `-port` / `-bus-port`).
- Only database `0` exists in cluster mode. `SELECT 1` fails.
- `KEYS`, `SCAN`, `DBSIZE`, `FLUSHALL` act on **one node** only. Tools must loop over all masters (`redis-cli --cluster call redis-1:6379 DBSIZE`).
- `nodes.conf` is written by Redis. Never edit it. To start over, remove the containers: `docker compose down`, then `up -d`.
- If **all** nodes restart and get new IPs at once, they cannot find each other through their old `nodes.conf`. Fine for a lab (`down` + `up`); in production, give nodes stable addresses.
- A cluster needs at least 3 masters to vote. Replicas are optional but without them losing one master loses its slots.

## Try next

- Write 1000 keys through any node, then count per master: `docker compose exec redis-1 redis-cli --cluster call redis-1:6379 DBSIZE`.
- Follow the failover exercise above and watch `docker compose logs -f redis-1` while it happens (`FAIL message received`, `Cluster state changed`).
- Python: `from redis.cluster import RedisCluster; rc = RedisCluster(host="redis-1", port=6379)` from a container in this network, then `rc.set("foo", "bar")`.
- Read `CLUSTER SHARDS` output and find each shard's `hostname` field.

## Clean up

```sh
docker compose down
```
