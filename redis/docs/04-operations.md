# Operations

Commands are shown for Docker Compose (this repo). On a native install drop the `docker compose exec redis` prefix and run `redis-cli` directly (add `-a` / `--user` if auth is on).

## Start / stop / restart

| Action | Docker Compose | Native (systemd) |
| --- | --- | --- |
| Start | `docker compose up -d` | `sudo systemctl start redis-server` |
| Stop (clean) | `docker compose stop redis` | `sudo systemctl stop redis-server` |
| Restart | `docker compose restart redis` | `sudo systemctl restart redis-server` |
| Apply compose changes | `docker compose up -d` | |
| Shut down from a client | `redis-cli SHUTDOWN` (saves first if `save` rules exist) | same |

A clean stop (SIGTERM, what `docker compose stop` sends) makes Redis fsync the AOF and, if RDB is configured, write a final snapshot. `docker compose kill` (SIGKILL) skips that: you lose whatever was not on disk yet.

Redis has no "reload config" signal. Change settings live with `CONFIG SET`, or edit the file and restart.

## Logs

```sh
docker compose logs -f redis
```

Lines look like:

```
1:M 22 Dec 2026 10:15:32.123 * Ready to accept connections tcp
1:M 22 Dec 2026 10:20:32.001 * 100 changes in 300 seconds. Saving...
1:M 22 Dec 2026 10:20:32.004 * Background saving started by pid 42
42:C 22 Dec 2026 10:20:32.030 * DB saved on disk
│ │                          └ level: . debug  - verbose  * notice  # warning
│ └ role: M master, S replica, C forked child (RDB/AOF), X sentinel
└ pid
```

Read the startup lines once: Redis warns about `vm.overcommit_memory`, transparent huge pages, and config issues there.

## INFO: the dashboard

`INFO` prints everything; `INFO <section>` one part.

| Section | Look at |
| --- | --- |
| `server` | `redis_version`, `uptime_in_seconds`, `config_file`, `io_threads_active` |
| `clients` | `connected_clients`, `blocked_clients`, `maxclients` |
| `memory` | `used_memory_human`, `used_memory_rss_human`, `maxmemory_human`, `maxmemory_policy`, `mem_fragmentation_ratio` |
| `persistence` | `rdb_last_bgsave_status`, `rdb_changes_since_last_save`, `aof_enabled`, `aof_last_write_status`, `loading` |
| `stats` | `instantaneous_ops_per_sec`, `keyspace_hits` / `keyspace_misses`, `evicted_keys`, `expired_keys`, `rejected_connections` |
| `replication` | `role`, `connected_slaves`, `master_link_status`, offsets |
| `cpu` | `used_cpu_sys`, `used_cpu_user` |
| `commandstats` | calls, total and per-call µs for each command |
| `errorstats` | count of each error type (`OOM`, `NOAUTH`, `WRONGTYPE`, ...) |
| `latencystats` | per-command latency percentiles (Redis 7+) |
| `keyspace` | `db0:keys=...,expires=...` |

```sh
docker compose exec redis redis-cli INFO memory | grep -E 'used_memory_human|maxmemory_human|fragmentation_ratio'
docker compose exec redis redis-cli --stat        # one line per second: keys, mem, clients, requests
```

Hit ratio = `keyspace_hits / (keyspace_hits + keyspace_misses)`. For a cache, watch it together with `evicted_keys`.

## MONITOR: see every command (carefully)

```sh
docker compose exec redis redis-cli MONITOR
```

Prints every command every client sends, live. Great on a laptop to see what your app really does. **On a busy production server it can halve throughput**, and it shows sensitive values (including `AUTH` arguments in older versions). Run it for seconds, not minutes.

## SLOWLOG: commands that took too long

```sh
docker compose exec redis redis-cli SLOWLOG GET 10     # id, timestamp, duration µs, command + args, client
docker compose exec redis redis-cli SLOWLOG LEN
docker compose exec redis redis-cli SLOWLOG RESET
```

Records commands slower than `slowlog-log-slower-than` (10,000 µs by default). Only **execution** time counts, not network or queueing time. Typical offenders: `KEYS`, `SMEMBERS` / `HGETALL` / `LRANGE 0 -1` on huge collections, `DEL` of huge keys (use `UNLINK`), long Lua scripts.

## LATENCY: spikes and their causes

```sh
docker compose exec redis redis-cli CONFIG SET latency-monitor-threshold 100   # ms
docker compose exec redis redis-cli LATENCY LATEST
docker compose exec redis redis-cli LATENCY DOCTOR       # human-readable analysis and advice
docker compose exec redis redis-cli --latency            # client-side round-trip, live
docker compose exec redis redis-cli --latency-history    # same, one line every 15 s
docker compose exec redis redis-cli --intrinsic-latency 10   # latency of the host itself (run ON the host)
```

Latency events include `command`, `fast-command`, `fork` (snapshots), `aof-fsync-always`, `expire-cycle`, `eviction-cycle`.

## Memory: who uses it?

```sh
docker compose exec redis redis-cli MEMORY USAGE user:42:profile     # bytes for one key (incl. overhead)
docker compose exec redis redis-cli MEMORY DOCTOR
docker compose exec redis redis-cli MEMORY STATS
docker compose exec redis redis-cli --bigkeys       # biggest key per type (SCAN-based, safe)
docker compose exec redis redis-cli --memkeys       # biggest keys by memory
docker compose exec redis redis-cli --scan --pattern 'session:*' | head
```

`--bigkeys` / `--memkeys` use `SCAN` and are safe on production, but still add load: run them off-peak or against a replica.

## Backups

### RDB copy (simplest, recommended)

```sh
docker compose exec redis redis-cli BGSAVE
# wait until it is done:
docker compose exec redis redis-cli INFO persistence | grep -E 'rdb_bgsave_in_progress|rdb_last_bgsave_status'
docker compose cp redis:/data/dump.rdb ./backup-$(date +%F).rdb
```

`dump.rdb` is replaced atomically (written to a temp file, then renamed), so copying it is always safe. `LASTSAVE` returns the Unix time of the last successful save. Ship copies **off the host** and test restoring them.

Also possible from any client: `redis-cli --rdb backup.rdb` asks the server for a fresh RDB over the network.

### Restore

1. Stop Redis.
2. Put the backup in `dir` as `dump.rdb`.
3. If AOF is enabled, Redis would load the AOF instead: move `appendonlydir/` away, start with `appendonly no`, then `CONFIG SET appendonly yes` (it builds a new AOF from the data), and make the config match.
4. Start Redis, check `DBSIZE` and a few keys.

### AOF rewrite

```sh
docker compose exec redis redis-cli BGREWRITEAOF
docker compose exec redis redis-cli INFO persistence | grep aof_rewrite
```

Normally automatic (`auto-aof-rewrite-percentage`). After a rewrite the AOF is a compact base file plus a small incremental file.

## Health checks

```yaml
healthcheck:
  test: ["CMD-SHELL", "redis-cli ping | grep -q PONG"]
```

`PING` answers `PONG` when Redis can serve; while loading a big dataset it answers `LOADING ...`, so the container reports unhealthy until ready. With a password, set `REDISCLI_AUTH` in the container's environment or use `redis-cli -a ... --no-auth-warning`.

## Upgrading safely

- **Read the release notes** for breaking changes between majors (e.g. defaults, removed commands, ACL category changes).
- RDB files are **forward-compatible only**: a newer Redis reads an older RDB, an older Redis cannot read a newer one. Take a backup before upgrading; you cannot simply downgrade the data.
- Pin exact versions in production (`redis:8.x.y-alpine`) and upgrade deliberately.
- Single instance: `BGSAVE`, copy the backup, change the image tag, `docker compose up -d`, check `INFO server` and data.
- With replication (near-zero downtime): upgrade the replica(s) first, let them sync, fail over (`SENTINEL FAILOVER mymaster` or `CLUSTER FAILOVER` on the replica), then upgrade the old primary.
- Moving between Redis and Valkey: Valkey 8 reads RDB files from Redis up to 7.2. Data from Redis 7.4+ / 8 may use newer RDB formats Valkey cannot read: migrate through replication or a dump/restore tool, and test first.
