# Redis Cheatsheet

In this repo, prefix commands with `docker compose exec redis` (e.g. `docker compose exec redis redis-cli INFO memory`).

## redis-cli

| Command | What it does |
| --- | --- |
| `redis-cli` | Interactive prompt on `127.0.0.1:6379` |
| `redis-cli -h host -p 6379` | Connect elsewhere |
| `redis-cli -n 2` | Use database 2 |
| `redis-cli -a pw --no-auth-warning` | Password for `default` (`REDISCLI_AUTH=pw` avoids it in `ps`/history) |
| `redis-cli --user app -a pw` | Log in as an ACL user |
| `redis-cli -u redis://user:pw@host:6379/0` | Connect with a URL |
| `redis-cli GET k` | Run one command and exit |
| `redis-cli -c` | Cluster mode: follow `MOVED` / `ASK` redirects |
| `redis-cli --raw` / `--no-raw` | Force raw / formatted output (raw is automatic when piped) |
| `redis-cli -r 5 -i 1 INFO stats` | Repeat a command 5 times, every 1 s |
| `redis-cli --scan --pattern 'user:*'` | List matching keys with `SCAN` (safe) |
| `redis-cli --bigkeys` / `--memkeys` | Biggest keys per type / by memory (`SCAN`-based) |
| `redis-cli --stat` | Live one-line stats per second |
| `redis-cli --latency` / `--latency-history` | Measure round-trip latency |
| `redis-cli --rdb dump.rdb` | Download an RDB snapshot from the server |
| `redis-cli --pipe < cmds.txt` | Mass insert |
| `redis-cli -p 26379` | Talk to a Sentinel |
| `HELP SET` (in the prompt) | Syntax of a command |

## Keys

| Command | What it does |
| --- | --- |
| `EXISTS k [k ...]` | How many of the keys exist |
| `TYPE k` | `string`, `hash`, `list`, `set`, `zset`, `stream`, `none` |
| `DEL k` / `UNLINK k` | Delete (`UNLINK` frees memory in the background) |
| `EXPIRE k 60` / `PEXPIRE k 1500` | Set TTL in s / ms |
| `TTL k` / `PTTL k` | Remaining TTL (`-1` none, `-2` missing) |
| `PERSIST k` | Remove TTL |
| `RENAME k new` | Rename (overwrites `new`) |
| `SCAN 0 MATCH user:* COUNT 100` | Iterate keys; repeat with the returned cursor until `0` |
| `KEYS pattern` | **Avoid in production**: blocks the server |
| `OBJECT ENCODING k` / `MEMORY USAGE k` | Internal encoding / bytes used |
| `DBSIZE` | Number of keys in the current database |

## Strings

| Command | What it does |
| --- | --- |
| `SET k v [EX s \| PX ms] [NX \| XX] [KEEPTTL] [GET]` | Set; `NX` = only if missing, `XX` = only if exists |
| `GET k` / `MGET k1 k2` | Read one / many |
| `MSET k1 v1 k2 v2` | Write many |
| `INCR k` / `INCRBY k 5` / `DECR k` / `INCRBYFLOAT k 0.5` | Atomic counters |
| `GETDEL k` / `GETEX k EX 60` | Read and delete / read and set TTL |
| `APPEND k v` / `STRLEN k` | Append / length |
| `SETBIT k 7 1` / `BITCOUNT k` | Bitmaps |

## Hashes

| Command | What it does |
| --- | --- |
| `HSET k f1 v1 f2 v2` | Set fields |
| `HGET k f` / `HMGET k f1 f2` | Read fields |
| `HGETALL k` | All fields and values (careful with huge hashes) |
| `HINCRBY k f 1` | Atomic counter in a field |
| `HDEL k f` / `HEXISTS k f` / `HLEN k` | Delete / test / count fields |
| `HSCAN k 0 MATCH a* COUNT 100` | Iterate a big hash |
| `HEXPIRE k 60 FIELDS 1 f` | TTL for one field (Redis 7.4+) |

## Lists

| Command | What it does |
| --- | --- |
| `LPUSH k a b` / `RPUSH k a b` | Push left / right |
| `LPOP k` / `RPOP k [count]` | Pop |
| `BLPOP k 5` / `BRPOP k 0` | Blocking pop (timeout s, `0` = forever) |
| `LRANGE k 0 -1` | All items (careful with huge lists) |
| `LLEN k` / `LINDEX k 0` | Length / item at index |
| `LTRIM k 0 99` | Keep only the first 100 (capped list) |
| `LMOVE src dst LEFT RIGHT` | Move an item atomically (reliable queue pattern) |

## Sets

| Command | What it does |
| --- | --- |
| `SADD k a b` / `SREM k a` | Add / remove members |
| `SISMEMBER k a` / `SMISMEMBER k a b` | Membership |
| `SCARD k` | Count (O(1)) |
| `SMEMBERS k` | All members (careful with huge sets) |
| `SINTER a b` / `SUNION a b` / `SDIFF a b` | Set algebra (`...STORE dst` variants) |
| `SRANDMEMBER k 3` / `SPOP k` | Random members |
| `SSCAN k 0 COUNT 100` | Iterate |

## Sorted sets

| Command | What it does |
| --- | --- |
| `ZADD k 100 alice 250 bob` | Add with scores (`NX`, `XX`, `GT`, `LT` options) |
| `ZINCRBY k 10 alice` | Add to a score |
| `ZRANGE k 0 9 REV WITHSCORES` | Top 10, highest first |
| `ZRANGE k 100 200 BYSCORE` | By score range (`(100` = exclusive) |
| `ZRANK k alice` / `ZREVRANK k alice` / `ZSCORE k alice` | Position / score |
| `ZCARD k` / `ZCOUNT k 0 100` | Count all / in a score range |
| `ZREMRANGEBYSCORE k -inf 1700000000` | Trim old entries (time-indexed sets) |
| `ZPOPMIN k` / `BZPOPMIN k 5` | Priority queue |

## Streams

| Command | What it does |
| --- | --- |
| `XADD s MAXLEN ~ 10000 * f v` | Append (`*` = auto ID), cap length |
| `XLEN s` / `XRANGE s - + COUNT 10` / `XREVRANGE s + - COUNT 1` | Length / read range |
| `XREAD COUNT 10 BLOCK 5000 STREAMS s $` | Wait for new entries (no group) |
| `XGROUP CREATE s g 0 MKSTREAM` | Create a consumer group (`$` = only new entries) |
| `XREADGROUP GROUP g c COUNT 10 BLOCK 5000 STREAMS s >` | Read as consumer `c` |
| `XACK s g id` | Acknowledge |
| `XPENDING s g` / `XPENDING s g - + 10` | Pending summary / details |
| `XAUTOCLAIM s g c 60000 0` | Take over entries idle for 60 s |
| `XINFO STREAM s` / `XINFO GROUPS s` / `XINFO CONSUMERS s g` | Inspect |
| `XTRIM s MINID ~ 1700000000000` | Drop entries older than an ID |

## Pub/Sub

| Command | What it does |
| --- | --- |
| `PUBLISH ch msg` | Send; returns number of receivers |
| `SUBSCRIBE ch` / `PSUBSCRIBE news.*` | Listen to a channel / pattern |
| `PUBSUB CHANNELS` / `PUBSUB NUMSUB ch` | Active channels / subscriber count |
| `SPUBLISH` / `SSUBSCRIBE` | Sharded Pub/Sub (Cluster, Redis 7+) |

## Transactions and scripts

| Command | What it does |
| --- | --- |
| `MULTI` ... `EXEC` / `DISCARD` | Run queued commands atomically |
| `WATCH k` | Abort `EXEC` if `k` changed (optimistic locking) |
| `EVAL "return redis.call('GET', KEYS[1])" 1 k` | Run a Lua script atomically |
| `FUNCTION LOAD` / `FCALL` | Stored functions (Redis 7+) |

## Server / admin

| Command | What it does |
| --- | --- |
| `PING` | `PONG` when ready (`LOADING` while loading) |
| `INFO [section]` | Stats: `server`, `clients`, `memory`, `persistence`, `stats`, `replication`, `commandstats`, `errorstats`, `keyspace` |
| `CLIENT LIST` / `CLIENT KILL ID 42` | Connections / drop one |
| `CLIENT SETNAME web-1` | Name your connection (shows in `CLIENT LIST`, `SLOWLOG`) |
| `SLOWLOG GET 10` / `SLOWLOG RESET` | Slowest recent commands |
| `LATENCY DOCTOR` / `LATENCY LATEST` | Latency analysis (`latency-monitor-threshold` > 0) |
| `MEMORY DOCTOR` / `MEMORY STATS` | Memory analysis |
| `MONITOR` | Every command live. **Not on busy production** |
| `CONFIG RESETSTAT` | Zero `INFO` stats counters |
| `FLUSHDB ASYNC` / `FLUSHALL ASYNC` | Delete everything (current DB / all) in the background |
| `SHUTDOWN [NOSAVE \| SAVE]` | Stop the server |
| `DEBUG ...` | Disabled by default (`enable-debug-command`) |

## ACL

| Command | What it does |
| --- | --- |
| `AUTH user pw` / `AUTH pw` | Log in (named user / `default`) |
| `ACL WHOAMI` | Current user |
| `ACL LIST` / `ACL USERS` / `ACL GETUSER app` | Inspect users |
| `ACL SETUSER app on >pw ~app:* +@read +@write -@dangerous` | Create / change a user |
| `ACL DELUSER app` | Delete a user |
| `ACL CAT` / `ACL CAT dangerous` | Categories / commands in one |
| `ACL DRYRUN app SET k v` | Would this be allowed? |
| `ACL LOG [N]` / `ACL LOG RESET` | Denied commands and failed logins |
| `ACL SAVE` / `ACL LOAD` | Write to / reload from the `aclfile` |
| `ACL GENPASS` | Random strong password |

## Config

| Command | What it does |
| --- | --- |
| `CONFIG GET 'maxmemory*'` | Read settings (glob) |
| `CONFIG SET maxmemory-policy allkeys-lru` | Change at runtime |
| `CONFIG REWRITE` | Save running config to the config file |
| `INFO server` → `config_file` | Which file was loaded |

## Persistence

| Command | What it does |
| --- | --- |
| `BGSAVE` | RDB snapshot in the background (`BGSAVE SCHEDULE` if an AOF rewrite runs) |
| `SAVE` | Foreground snapshot: **blocks everything** |
| `LASTSAVE` | Unix time of the last successful save |
| `BGREWRITEAOF` | Compact the AOF |
| `INFO persistence` | `rdb_last_bgsave_status`, `aof_enabled`, `aof_last_write_status`, `loading` |
| `CONFIG SET appendonly yes` | Turn on AOF live (builds it from the dataset) |

## Replication and Sentinel

| Command | What it does |
| --- | --- |
| `REPLICAOF host 6379` / `REPLICAOF NO ONE` | Become a replica / promote to primary |
| `INFO replication` | Role, replicas, offsets, link status |
| `WAIT 1 1000` | Block until 1 replica acknowledged previous writes (or 1000 ms) |
| `ROLE` | Short role info |
| `SENTINEL GET-MASTER-ADDR-BY-NAME mymaster` | Current primary address (port 26379) |
| `SENTINEL MASTERS` / `SENTINEL REPLICAS mymaster` / `SENTINEL SENTINELS mymaster` | What Sentinel knows |
| `SENTINEL CKQUORUM mymaster` | Can these sentinels authorize a failover? |
| `SENTINEL FAILOVER mymaster` | Force a failover (no agreement needed) |
| `SENTINEL RESET mymaster` | Forget replicas/sentinels and rediscover |

## Cluster

| Command | What it does |
| --- | --- |
| `redis-cli --cluster create ip1:6379 ... --cluster-replicas 1` | Create a cluster |
| `redis-cli --cluster check host:6379` / `info` | Health / summary |
| `redis-cli --cluster reshard host:6379` / `rebalance` | Move slots |
| `redis-cli --cluster add-node new:6379 host:6379 [--cluster-slave]` | Add a node |
| `redis-cli --cluster call host:6379 DBSIZE` | Run a command on every node |
| `CLUSTER INFO` / `CLUSTER NODES` / `CLUSTER SHARDS` | State / nodes / slot layout |
| `CLUSTER KEYSLOT k` | Which slot a key maps to |
| `CLUSTER FAILOVER` (on a replica) | Manual, safe failover |
| `READONLY` | Allow reads from a replica on this connection |

## Docker one-liners

```sh
# Throw-away Redis + prompt
docker run --rm -d --name redis redis:8-alpine && docker exec -it redis redis-cli

# Same with Valkey
docker run --rm -d --name valkey valkey/valkey:8-alpine && docker exec -it valkey valkey-cli

# Persistent Redis with AOF in a named volume
docker run -d --name redis -v redis-data:/data redis:8-alpine redis-server --appendonly yes

# Cache-style Redis: memory cap, LRU, no persistence
docker run -d --name cache redis:8-alpine redis-server --maxmemory 256mb --maxmemory-policy allkeys-lru --save "" --appendonly no

# One-off redis-cli against a Compose service from a temporary container
docker run --rm -it --network <project>_default redis:8-alpine redis-cli -h redis

# Copy a snapshot out
docker compose exec redis redis-cli BGSAVE && docker compose cp redis:/data/dump.rdb ./dump.rdb

# Version
docker run --rm redis:8-alpine redis-server --version
```

## Snippets

### Compose service (internal only, with health check)

```yaml
redis:
  image: redis:8-alpine
  command: ["redis-server", "--appendonly", "yes", "--requirepass", "${REDIS_PASSWORD:?set in .env}"]
  environment:
    REDISCLI_AUTH: "${REDIS_PASSWORD:?set in .env}"
  volumes:
    - redis-data:/data
  healthcheck:
    test: ["CMD-SHELL", "redis-cli ping | grep -q PONG"]
    interval: 5s
    timeout: 3s
    retries: 5
  # no ports:
```

### redis-py

```python
import redis

r = redis.Redis(host="redis", port=6379, password=None, decode_responses=True)
r.set("k", "v", ex=60)
r.get("k")
for key in r.scan_iter(match="user:*", count=1000):   # never r.keys() in production
    ...
pipe = r.pipeline()                                    # many commands, one round trip
pipe.incr("a"); pipe.expire("a", 60); pipe.execute()
```

### Simple lock (single instance)

```
SET lock:job42 <random-token> NX EX 30     # acquire; nil = someone else holds it
# ... work ...
# release only if still ours (Lua: atomic check-and-delete)
EVAL "if redis.call('GET', KEYS[1]) == ARGV[1] then return redis.call('DEL', KEYS[1]) else return 0 end" 1 lock:job42 <random-token>
```

### Fixed-window rate limit

```
INCR rate:ip:203.0.113.9:202612221015     # key per minute
EXPIRE rate:ip:203.0.113.9:202612221015 60 NX
# reject if the INCR result > limit
```
