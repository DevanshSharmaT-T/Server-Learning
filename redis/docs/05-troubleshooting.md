# Troubleshooting

First steps, always:

```sh
docker compose ps                                  # is it running and healthy?
docker compose logs --tail 50 redis                # Redis explains most failures here
docker compose exec redis redis-cli PING           # does it answer, and what?
docker compose exec redis redis-cli INFO           # memory, persistence, replication, errorstats
```

Errors from Redis start with an upper-case code (`NOAUTH`, `OOM`, `MISCONF`, ...). Client libraries often turn the code into an exception class and keep only the message, so search for the message text too.

---

## `Could not connect to Redis at 127.0.0.1:6379: Connection refused`

**Cause:** Nothing listens at that address. Usually one of:

- Redis is not running (crashed at startup: check the logs for `FATAL CONFIG FILE ERROR` or a permission error).
- You are connecting to `127.0.0.1` from **another container**. Inside a container, `127.0.0.1` is that container itself. Use the service name (`redis`).
- You run `redis-cli` on the host but the port is not published (on purpose, in this repo).
- Redis listens only on `127.0.0.1` (`bind 127.0.0.1` from the stock `redis.conf`) and you connect from elsewhere.

**Fix:**

```sh
docker compose ps
docker compose exec redis redis-cli PING                  # from inside its own container
docker compose exec app sh -c 'nc -zv redis 6379'         # from the app container (if nc exists)
docker compose exec redis redis-cli CONFIG GET bind
```

In application config use `REDIS_HOST=redis`, not `localhost`.

---

## `NOAUTH Authentication required.`

**Cause:** The server requires a password (`requirepass`, or the `default` ACL user is `off` or has a password) and the client sent **no** credentials.

**Fix:** Give the client its credentials: `redis-cli -a <password>` (or `--user <name> -a <password>`, or `REDISCLI_AUTH`), `redis.Redis(password=...)` / `username=...`, or a URL `redis://user:pass@host:6379/0`. Check the variable actually reaches the container: `docker compose exec app printenv | grep REDIS`.

Do not remove the password to make the error go away. Practice: [Lab 01](../labs/01-noauth/).

---

## `WRONGPASS invalid username-password pair or user is disabled.`

**Cause:** Credentials were sent but rejected: wrong password, wrong user name, the user does not exist, or the user is `off`. Also seen when a client sends only a password (`AUTH pw`, which means user `default`) but the password belongs to a named user.

**Fix:**

```sh
redis-cli --user admin -a <admin-pw> ACL LOG 10        # who failed, from where, why
redis-cli --user admin -a <admin-pw> ACL GETUSER app   # flags: on/off, passwords (hashed)
```

Check for stray whitespace or a trailing newline in password files and environment variables.

---

## `NOPERM ...`

```
NOPERM User app has no permissions to run the 'flushall' command
NOPERM No permissions to access a key
```

**Cause:** Authenticated, but the user's ACL does not allow this command, key, or channel.

**Fix:** `ACL LOG` shows the exact command and key. `ACL DRYRUN app <command...>` tests a rule change before applying it. Widen the user's rules only as far as needed. See [usecase 05](../usecases/05-auth-and-acl/).

---

## `OOM command not allowed when used memory > 'maxmemory'.`

**Cause:** `used_memory` reached `maxmemory` and the policy is `noeviction` (the default), or a `volatile-*` policy with no keys that have a TTL. Writes are refused; reads and `DEL` still work.

**Fix:** First decide what this Redis is.

```sh
redis-cli INFO memory | grep -E 'used_memory_human|maxmemory_human|maxmemory_policy'
redis-cli --bigkeys
```

- A **cache**: `CONFIG SET maxmemory-policy allkeys-lru` (and put it in the config).
- A **data store**: find what grew (`--bigkeys`, `--memkeys`, keys without TTL that should have one), delete or expire it, or give Redis more memory deliberately.

Practice: [Lab 03](../labs/03-oom-maxmemory/).

---

## `MISCONF Redis is configured to save RDB snapshots, but it's currently unable to persist to disk...`

Full message:

```
MISCONF Redis is configured to save RDB snapshots, but it's currently unable to persist to disk. Commands that may modify the data set are disabled, because this instance is configured to report errors during writes if RDB snapshotting fails (stop-writes-on-bgsave-error option). Please check the Redis logs for details about the RDB error.
```

**Cause:** The last background save failed, and `stop-writes-on-bgsave-error yes` blocks writes until one succeeds. The log has the real reason, just before `Background saving error`:

| Log says | Cause |
| --- | --- |
| `Read-only file system` | `dir` is on a read-only mount |
| `Permission denied` | `dir` not writable by the user Redis runs as (uid 999 in Docker) |
| `No space left on device` | Disk full |
| `Can't save in background: fork: Cannot allocate memory` | Not enough memory to fork; typically `vm.overcommit_memory = 0` on the host |

**Fix:** Fix the cause, then `BGSAVE` and check `rdb_last_bgsave_status:ok`. For the fork case, on the **host**: `sudo sysctl vm.overcommit_memory=1` (persist it in `/etc/sysctl.d/`). Do not "fix" it with `stop-writes-on-bgsave-error no`: that hides the fact that nothing is being saved. Practice: [Lab 04](../labs/04-misconf-cant-persist/).

---

## `WRONGTYPE Operation against a key holding the wrong kind of value`

**Cause:** The key exists with a different type than the command expects. For example `LPUSH session:1 x` when `session:1` is a string, or two parts of an app using the same key name for different things.

**Fix:**

```sh
redis-cli TYPE session:1
redis-cli OBJECT ENCODING session:1
```

Rename one usage (`session:1` vs `session:1:events`). Namespacing keys per feature (`<object>:<id>:<field>`) prevents it.

---

## `READONLY You can't write against a read only replica.`

**Cause:** The client writes to a replica: after a failover it still talks to the old primary (now a replica), or it was configured with a replica's address.

**Fix:** Connect through Sentinel (`master_for`) or a cluster-aware client so the client follows failovers. Check roles with `INFO replication`. See [usecase 06](../usecases/06-replication-sentinel/).

---

## `LOADING Redis is loading the dataset in memory`

**Cause:** Redis just started and is still reading the RDB / AOF. Large datasets take a while.

**Fix:** Wait. Health checks correctly report "unhealthy" during loading; clients should retry. `INFO persistence` shows `loading:1` and progress (`loading_loaded_perc`).

---

## `DENIED Redis is running in protected mode because protected mode is enabled and no password is set for the default user...`

**Cause:** `protected-mode yes`, the `default` user has no password, and the client is not on loopback. Redis protects itself from being exposed by accident.

**Fix:** Set a password or ACL users (best), or bind to a private interface and set `protected-mode no` only if the network is truly private.

---

## `KEYS *` (or another big command) freezes everything

**Symptom:** All clients stall for tens of ms to seconds at a time; health checks time out; `redis-cli --latency` spikes.

**Cause:** Commands run one at a time. An O(N) command on a large keyspace or collection blocks everyone: `KEYS`, `SMEMBERS` / `HGETALL` / `LRANGE 0 -1` on huge keys, `DEL` on a huge key, `FLUSHALL` without `ASYNC`, long Lua scripts.

**Fix:**

```sh
redis-cli SLOWLOG GET 10
redis-cli INFO commandstats | sort -t= -k4 -nr | head      # rough: commands by total µs
```

- `KEYS` → `SCAN` with `MATCH` and `COUNT` (or, better, maintain a set/sorted-set index).
- `DEL` big key → `UNLINK` (frees memory in a background thread).
- `FLUSHALL` → `FLUSHALL ASYNC`.
- Big collections → paginate (`HSCAN`, `SSCAN`, `ZSCAN`, `LRANGE 0 99`).
- Block the command for apps with ACLs (`-keys` or `-@dangerous`).

Practice: [Lab 05](../labs/05-keys-freezes-app/).

---

## Memory fragmentation

**Symptom:** `used_memory_rss` (what the OS sees) is much larger than `used_memory` (what Redis's data needs); the container gets close to its memory limit though the data did not grow.

```sh
redis-cli INFO memory | grep -E '^used_memory:|^used_memory_rss:|mem_fragmentation_ratio|allocator_frag_ratio'
redis-cli MEMORY DOCTOR
```

| `mem_fragmentation_ratio` | Meaning |
| --- | --- |
| ~1.0 – 1.5 | Normal |
| > 1.5 | Fragmentation: memory freed by deleted/changed keys not returned to the OS |
| < 1.0 | Part of Redis is swapped out: latency will suffer. Fix memory limits / swap |

**Cause:** Many keys of varying sizes written and deleted (e.g. after a mass expiry or eviction). On a nearly empty instance the ratio is meaningless (small numbers).

**Fix:** Enable active defragmentation (jemalloc, the default allocator on Linux): `CONFIG SET activedefrag yes`. Tune `active-defrag-threshold-lower` and CPU limits if needed. A restart (with persistence, or a replica failover) also compacts memory.

---

## Replication lag / replica keeps resyncing

**Symptom:** Replicas serve stale data; `master_link_status:down`; logs repeat `Full resync` or `MASTER <-> REPLICA sync started`; `client-output-buffer-limit` disconnects in the primary's log.

```sh
redis-cli -h <primary> INFO replication      # slaveN:...,offset=...,lag=...  and master_repl_offset
redis-cli -h <replica> INFO replication      # master_link_status, master_last_io_seconds_ago, master_sync_in_progress
```

Lag in bytes = primary's `master_repl_offset` − replica's `offset`. `lag=` is seconds since the replica's last acknowledgement.

**Causes and fixes:**

| Cause | Fix |
| --- | --- |
| Network between nodes slow or flaky | Check bandwidth/latency; keep primary and replicas close |
| Backlog too small: every short disconnect triggers a **full** resync | Raise `repl-backlog-size` (e.g. 64mb – 512mb on busy primaries) |
| Replica output buffer limit hit during full sync, so the sync restarts forever | Raise `client-output-buffer-limit replica 256mb 64mb 60` (or higher) |
| Replica too slow (disk, CPU, big `DEL`s) | Check replica's `SLOWLOG`, `INFO persistence`; consider `repl-diskless-load` |
| Replica cannot authenticate | `masterauth` / `masteruser` missing: log shows `NOAUTH` / `WRONGPASS` from the primary |

---

## The container restarts in a loop

**Cause:** Usually a config error or missing permissions at startup.

**Fix:**

```sh
docker compose logs redis | head -30
docker compose run --rm redis redis-server /usr/local/etc/redis/redis.conf    # run it in the foreground
```

Look for `FATAL CONFIG FILE ERROR` (the line number and the bad line are printed), `Can't chdir to '<dir>'`, or `Permission denied` on the data or config file.
