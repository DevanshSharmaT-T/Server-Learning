# 02 — Persistence: RDB and AOF

**Level:** 🟢 Beginner · **Time:** ~20 min

## Goal

Run Redis from a mounted `redis.conf` with both persistence mechanisms enabled (RDB snapshots and the append-only file), writing into a named volume, and prove the data survives a restart and a container recreation.

## Diagram

```
                ┌─ container redis ─────────────────────────────┐
 SET / HSET ──> │ memory ──every write──> appendonlydir/ (AOF)  │──┐
                │   │                                           │  │  volume
                │   └──fork, every N changes──> dump.rdb (RDB)  │──┤  redis-data
                └───────────────────────────────────────────────┘  │  (/data)
 on start:  Redis reads appendonlydir/ (if AOF on) else dump.rdb <──┘
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | Redis with `redis.conf` mounted read-only and a named volume on `/data` |
| `redis.conf` | Network, `dir`, RDB `save` rules, AOF settings, all commented |
| `verify.sh` | Writes a key, checks the files, restarts and recreates Redis, reads the key back |

## Run

```sh
docker compose up -d
docker compose exec redis redis-cli SET order:1001 paid
docker compose exec redis redis-cli BGSAVE
docker compose exec redis ls -la /data /data/appendonlydir
```

Output (abridged; sizes vary):

```
/data:
drwx------    3 redis    redis   4096 .
-rw-------    1 redis    redis    111 dump.rdb
drwx------    2 redis    redis   4096 appendonlydir

/data/appendonlydir:
-rw-------    1 redis    redis     89 appendonly.aof.1.base.rdb
-rw-------    1 redis    redis     56 appendonly.aof.1.incr.aof
-rw-------    1 redis    redis     88 appendonly.aof.manifest
```

Now throw the container away and make a new one:

```sh
docker compose up -d --force-recreate
docker compose exec redis redis-cli GET order:1001     # "paid"
```

## Walkthrough

### Loading a config file

```yaml
command: ["redis-server", "/usr/local/etc/redis/redis.conf"]
volumes:
  - ./redis.conf:/usr/local/etc/redis/redis.conf:ro
```

The image starts Redis **without** a config file by default (built-in defaults only). Passing a path as the first argument loads it. Any setting can also be given as a flag: `redis-server --appendonly yes`. Flags override the file.

Check what Redis is actually using:

```sh
docker compose exec redis redis-cli CONFIG GET appendonly
docker compose exec redis redis-cli INFO server | grep config_file
```

### RDB: point-in-time snapshots

```
save 3600 1 300 100 60 10000
```

"Snapshot if ≥1 change in 3600 s, or ≥100 changes in 300 s, or ≥10000 changes in 60 s." Redis **forks**; the child writes the whole dataset to `temp-<pid>.rdb` and renames it to `dump.rdb` when done. The parent keeps serving clients.

| RDB pros | RDB cons |
| --- | --- |
| One compact file, perfect for backups | You lose everything since the last snapshot on a crash |
| Fastest restart for big datasets | `fork()` on a large dataset can pause Redis briefly and needs spare RAM (copy-on-write) |

Trigger one yourself with `BGSAVE` (background). `SAVE` does it in the foreground and blocks every client: avoid it.

### AOF: a log of every write

```
appendonly yes
appendfsync everysec
```

Every write command is appended to a file. On restart, Redis replays it. Since Redis 7 the AOF is a **directory** of parts:

| File | Content |
| --- | --- |
| `appendonly.aof.1.base.rdb` | Base: a snapshot of the data (RDB format, because of `aof-use-rdb-preamble yes`) |
| `appendonly.aof.1.incr.aof` | Commands written since the base, in Redis protocol |
| `appendonly.aof.manifest` | Which files form the current AOF |

The log would grow forever, so Redis **rewrites** it in the background (`BGREWRITEAOF`, also automatic): a new base, an empty incr file.

| `appendfsync` | Durability | Speed |
| --- | --- | --- |
| `always` | Every write is on disk before the reply | Slowest |
| `everysec` (default) | Lose up to ~1 s on a crash or power cut | Fast; the usual choice |
| `no` | The OS decides when to flush (often ~30 s) | Fastest |

### Which one?

| You need | Use |
| --- | --- |
| A pure cache; losing it is fine | Neither (`save ""`, `appendonly no`) |
| Backups, can lose a few minutes | RDB only |
| Lose at most ~1 s | AOF `everysec` + RDB for backups (this usecase) |

When both are on, Redis loads the **AOF** at start, because it is the more complete of the two.

### The named volume

```yaml
- redis-data:/data
```

Without it, `/data` is an anonymous volume (the image declares `VOLUME /data`). It survives `restart` and even `up -d`, but `docker compose down` followed by `up` gives you a new, empty one. See [Lab 02](../../labs/02-data-lost-on-restart/).

## Verify

```sh
./verify.sh
```

It writes a key with a timestamp, runs `BGSAVE`, checks the files in `/data`, then restarts and recreates the container and reads the key back.

## Gotchas

- `docker compose restart` does **not** re-read `docker-compose.yml`. It does re-read `redis.conf`, because Redis reads the file at start. Editors that save by replacing the file (new inode) can leave a single-file bind mount pointing at the old content: recreate with `docker compose up -d --force-recreate`.
- Redis must be able to write in `dir`. If a snapshot fails, `stop-writes-on-bgsave-error yes` makes every write fail with `MISCONF ...`. See [Lab 04](../../labs/04-misconf-cant-persist/).
- Copying `dump.rdb` is a safe backup at any time: it is only ever replaced atomically (rename). Copying the AOF directory while Redis is writing can catch it mid-rewrite.
- Persistence is not replication. One disk, one copy. Usecase 06 adds a replica.
- The `fork()` needs memory headroom. On Linux hosts Redis logs `WARNING Memory overcommit must be enabled!` when `vm.overcommit_memory` is 0; set it to 1 on the host for production.

## Try next

- Crash Redis instead of stopping it cleanly: write a key, wait two seconds, `docker compose kill redis && docker compose up -d`. With AOF `everysec` the key is still there.
- Set `appendonly no` in `redis.conf`, `docker compose restart`, write a key, `docker compose kill redis`, start again: the key is gone if no snapshot happened since.
- Read the AOF: `docker compose exec redis cat /data/appendonlydir/appendonly.aof.1.incr.aof`. That is the Redis wire protocol (RESP).
- Run `BGREWRITEAOF` and list `appendonlydir/` again: the sequence number goes up.

## Clean up

Remove the stack **and** the volume:

```sh
docker compose down -v
```
