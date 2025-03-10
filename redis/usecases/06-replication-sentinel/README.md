# 06 — Replication and Sentinel

**Level:** 🔴 Advanced · **Time:** ~40 min

## Goal

Run a primary and a replica that copies it in real time, watched by three Sentinels that promote the replica automatically when the primary dies. Then do the failover yourself and watch it happen.

## Diagram

```
 writes ──> redis-primary:6379 ──replication──> redis-replica:6379 (read-only)
                  ▲                                   ▲
                  │   PING / INFO every second        │
        ┌─────────┴───────────┬───────────────────────┴┐
   sentinel-1:26379     sentinel-2:26379     sentinel-3:26379     (quorum 2)

 clients ask a sentinel "where is mymaster?"  ──>  redis-primary 6379
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | `redis-primary`, `redis-replica`, `sentinel-1..3` |
| `sentinel.conf` | Template: monitor `mymaster` at `redis-primary:6379`, quorum 2, 5 s down-after |
| `verify.sh` | Asks Sentinel who the master is, checks roles, replication, read-only replica, quorum. Does **not** fail over |

## Run

```sh
docker compose up -d
docker compose ps
```

Ask a sentinel who the master is:

```sh
docker compose exec sentinel-1 redis-cli -p 26379 SENTINEL GET-MASTER-ADDR-BY-NAME mymaster
```

```
1) "redis-primary"
2) "6379"
```

Write on the primary, read on the replica:

```sh
docker compose exec redis-primary redis-cli SET greeting hello
docker compose exec redis-replica redis-cli GET greeting     # "hello"
docker compose exec redis-replica redis-cli SET greeting x   # READONLY You can't write against a read only replica.
```

## Walkthrough

### Replication

```yaml
command: [redis-server, --replicaof, redis-primary, "6379", ...]
```

1. The replica connects and asks for a sync.
2. The primary forks, sends an RDB snapshot, then streams every write after it (**full sync**).
3. After a short disconnect, the replica asks to continue from its offset; if that part is still in the primary's backlog (`repl-backlog-size`), it gets only the missing bytes (**partial resync**).

```sh
docker compose exec redis-primary redis-cli INFO replication
```

```
role:master
connected_slaves:1
slave0:ip=redis-replica,port=6379,state=online,offset=1234,lag=0
master_repl_offset:1234
```

Replication is **asynchronous**: the primary answers `OK` before the replica has the write. A crash right after can lose the last writes. `WAIT 1 100` blocks until 1 replica confirms (or 100 ms pass), which narrows the window but is not a transaction guarantee.

`--replica-announce-ip redis-primary` makes each node announce a **host name** instead of its container IP, which can change on restart.

### Sentinel

Sentinel is the same `redis-server` binary in a different mode, on port 26379. Each sentinel:

1. Pings the master and replicas every second.
2. Marks the master **subjectively down** (`+sdown`) after `down-after-milliseconds` (5 s here) without a valid reply.
3. Asks the other sentinels. When `quorum` (2) agree: **objectively down** (`+odown`).
4. The sentinels elect a leader (needs a **majority** of all sentinels: 2 of 3). The leader picks the best replica, sends it `REPLICAOF NO ONE`, and points the other nodes at it.
5. Clients that ask Sentinel get the new address.

Why three? Quorum decides "is it down?", but the failover itself needs a majority of all sentinels. With 2 sentinels, losing one (often on the same machine as the dead master) blocks every failover. Run 3 or 5, on different machines.

### Sentinel rewrites its config

```yaml
command: [sh, -c, "[ -f /data/sentinel.conf ] || cp /etc/redis-sentinel/sentinel.conf /data/sentinel.conf; exec redis-sentinel /data/sentinel.conf"]
```

Sentinel stores what it learns (current master, replicas, other sentinels, the config epoch) **in its own config file**. A read-only file makes it refuse to start. So the template is mounted read-only and copied once into the container's `/data`. Look at a rewritten one:

```sh
docker compose exec sentinel-1 cat /data/sentinel.conf
```

`sentinel resolve-hostnames yes` lets the config use `redis-primary` instead of an IP; `sentinel announce-hostnames yes` makes Sentinel hand out host names to clients. Both exist since Redis 6.2.

### Failover, by hand

Terminal 1: watch the sentinels.

```sh
docker compose logs -f sentinel-1 sentinel-2 sentinel-3
```

Terminal 2: kill the primary.

```sh
docker compose stop redis-primary
```

Within ~10 s the logs show the sequence (abridged; exact fields vary by version):

```
+sdown master mymaster redis-primary 6379
+odown master mymaster redis-primary 6379 #quorum 2/2
+try-failover master mymaster redis-primary 6379
+elected-leader master mymaster redis-primary 6379
+selected-slave slave redis-replica:6379 redis-replica 6379 @ mymaster redis-primary 6379
+promoted-slave slave redis-replica:6379 ...
+switch-master mymaster redis-primary 6379 redis-replica 6379
```

```sh
docker compose exec sentinel-1 redis-cli -p 26379 SENTINEL GET-MASTER-ADDR-BY-NAME mymaster   # redis-replica
docker compose exec redis-replica redis-cli INFO replication | grep role                      # role:master
docker compose exec redis-replica redis-cli SET after failover                                # OK
```

Bring the old primary back:

```sh
docker compose start redis-primary
docker compose logs sentinel-1 | grep convert-to-slave
docker compose exec redis-primary redis-cli INFO replication | grep -E 'role|master_host'
```

It starts as a master (its command has no `--replicaof`), Sentinel notices and turns it into a **replica** of `redis-replica`. The names no longer match the roles; that is normal. `./verify.sh` still passes because it asks Sentinel who the master is.

To get back to the initial layout: `docker compose down && docker compose up -d`.

### Connecting from code

Clients must ask Sentinel, not hard-code the primary:

```python
from redis.sentinel import Sentinel

sentinel = Sentinel([("sentinel-1", 26379), ("sentinel-2", 26379), ("sentinel-3", 26379)], socket_timeout=0.5)
master = sentinel.master_for("mymaster", socket_timeout=0.5)   # follows failovers
replica = sentinel.slave_for("mymaster", socket_timeout=0.5)   # for reads
master.set("k", "v")
```

## Verify

```sh
./verify.sh
```

## Gotchas

- **A primary that restarts empty wipes its replicas.** If the primary has no persistence and is restarted by Docker faster than `down-after-milliseconds`, Sentinel never notices; the replica resyncs from an empty primary and deletes everything. That is why both nodes here have `--appendonly yes`.
- Asynchronous replication + failover = possible loss of the last writes, and a short **split brain** if the old primary is isolated but still reachable by some clients. `min-replicas-to-write 1` + `min-replicas-max-lag 10` makes a primary stop accepting writes when it cannot see its replica.
- Replicas are read-only by default (`replica-read-only yes`). Reading from them gives you slightly stale data.
- Sentinels behind NAT or port mapping announce addresses clients cannot reach. Use `sentinel announce-ip` / `announce-port` (and `replica-announce-ip`) in such setups.
- Sentinel does not shard. All data still fits on one node. For more data than one machine holds, see Redis Cluster (usecase 07).
- After editing `sentinel.conf`, existing sentinels keep their copy in `/data`. Run `docker compose down` (removes the containers and their copies) and `up -d`.

## Try next

- Stop the **replica** instead of the primary. What do the sentinel logs say (`+sdown slave`)? Is there a failover?
- Stop two sentinels and then the primary. Does a failover happen? (`SENTINEL CKQUORUM mymaster` explains why not.)
- Add a second replica service and watch `connected_slaves:2`.
- `docker compose exec redis-primary redis-cli WAIT 1 1000` after a write: returns the number of replicas that acknowledged.

## Clean up

```sh
docker compose down
```
