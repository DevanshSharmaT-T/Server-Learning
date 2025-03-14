# Core Concepts

## The big picture

```
                         ┌──────────────── Redis ─────────────────┐
 app ──TCP :6379─────────┤ event loop ──> one command at a time   │
 app ──"SET k v"────────>│                     │                  │
 redis-cli ──"GET k"────>│              ┌──────┴──────┐           │
                         │              │  keyspace   │  in RAM   │
                         │              │  k -> value │           │
                         │              └──────┬──────┘           │
                         └─────────────────────┼──────────────────┘
                                               └─(optional)─> disk: dump.rdb / appendonlydir/
```

Redis is a **server that keeps a dictionary in memory**. Clients send commands over TCP (`SET`, `GET`, `LPUSH`, ...), Redis runs them against that dictionary and replies. Disk is optional and only used to survive restarts.

## In-memory

All data lives in RAM. That is where the speed comes from: a typical command takes microseconds, and one Redis serves 100,000+ commands per second on modest hardware.

Consequences:

- **The dataset must fit in memory.** Plan for it, cap it (`maxmemory`), and decide what happens when it is full (eviction).
- **Persistence is a copy, not the home of the data.** RDB snapshots and the AOF exist so a restart can reload the data, not so Redis can hold more than RAM.
- Memory is expensive compared to disk. Redis is the wrong place for large, cold data.

## Single-threaded command execution

Redis runs commands **one at a time** on one main thread. No two commands ever run at the same moment.

```
client A: INCR counter ─┐
client B: INCR counter ─┼──> [INCR][INCR][GET][KEYS *.......................][PING]
client C: GET counter  ─┘                          ▲ everyone waits here ▲
```

- **Good:** every single command is atomic. Two clients doing `INCR counter` never lose an update. No locks needed for single commands.
- **Bad:** one slow command blocks everybody. `KEYS *` on a million keys, `HGETALL` on a giant hash, a long Lua script: every other client waits ([Lab 05](../labs/05-keys-freezes-app/)).
- Redis 6+ can use **I/O threads** (`io-threads`) for reading requests and writing replies on busy servers. Commands themselves still execute one at a time.
- Background work (snapshots, AOF rewrites, `UNLINK` of big keys) happens in forked processes or helper threads.

For several commands that must run together atomically, use `MULTI` / `EXEC` (a transaction) or a Lua script / function.

## Data types

Every key holds one value of one type. The command family tells you the type: `H*` hashes, `L*` lists, `S*` sets, `Z*` sorted sets, `X*` streams.

| Type | Looks like | Typical commands | Use for |
| --- | --- | --- | --- |
| **String** | `"hello"`, `"42"`, bytes (max 512 MB) | `SET`, `GET`, `INCR`, `MSET`, `SETEX`, `APPEND` | Cache entries, counters, flags, locks, serialized objects |
| **Hash** | `{name: Ada, lang: en}` | `HSET`, `HGET`, `HGETALL`, `HINCRBY`, `HDEL` | Objects with fields: a user profile, a cart |
| **List** | `[a, b, c]` ordered, duplicates allowed | `LPUSH`, `RPUSH`, `LPOP`, `BLPOP`, `LRANGE`, `LTRIM` | Simple queues, recent-items lists |
| **Set** | `{a, b, c}` unique, unordered | `SADD`, `SREM`, `SISMEMBER`, `SCARD`, `SINTER` | Tags, unique visitors, indexes |
| **Sorted set** | `{alice: 100, bob: 250}` unique, ordered by score | `ZADD`, `ZRANGE`, `ZREVRANGE`, `ZINCRBY`, `ZRANGEBYSCORE` | Leaderboards, priority queues, time-based indexes |
| **Stream** | append-only log of entries `id -> {field: value}` | `XADD`, `XRANGE`, `XREADGROUP`, `XACK` | Event logs, reliable work queues ([usecase 04](../usecases/04-pubsub-and-streams/)) |

Also built in: bitmaps (`SETBIT`, on strings), HyperLogLog (`PFADD`, `PFCOUNT`: approximate unique counts in 12 KB), geospatial indexes (`GEOADD`, `GEOSEARCH`), and Pub/Sub channels (not a type: messages are not stored). Redis 8 additionally ships JSON, time series, probabilistic structures (Bloom filters etc.), vector sets and the query engine; Valkey ships only the core types.

Using a command on the wrong type fails with `WRONGTYPE Operation against a key holding the wrong kind of value`.

## Keys and naming

The keyspace is **flat**: no tables, no folders. Structure comes from a naming convention:

```
<object>:<id>[:<sub-object>]

user:42:profile          hash with the profile of user 42
user:42:sessions         set of session ids of user 42
session:8f3a1c           string with the session data
cache:product:17         cached product JSON
rate:ip:203.0.113.9      request counter for rate limiting
```

- Colons are only a convention, but tools (Redis Insight, `redis-cli --scan --pattern 'user:*'`) rely on it.
- Keys are binary-safe and case-sensitive. Keep them short but readable; they use memory too.
- Prefix keys per application or environment when several share one Redis (`shop:cart:42`); ACLs can then restrict each app to its prefix (`~shop:*`).
- Redis has 16 numbered databases (`SELECT 0..15`). Prefer prefixes or separate instances: Cluster only supports database 0, and ACLs cannot restrict by database.

## Expiry: TTL

Any key can have a time to live:

```
SET session:8f3a1c "..." EX 1800      # expires in 30 min
EXPIRE cache:product:17 60            # set/replace the TTL of an existing key
TTL session:8f3a1c                    # seconds left; -1 = no TTL; -2 = no such key
PERSIST session:8f3a1c                # remove the TTL
```

- Expired keys are removed lazily (when touched) and by a background sampler, so memory is freed shortly after, not to the millisecond.
- `SET` on an existing key clears its TTL unless you add `KEEPTTL`.
- Since Redis 7.4, individual **hash fields** can expire too (`HEXPIRE`).

TTLs are the main tool for caches, sessions, rate limits and locks: data cleans itself up.

## Eviction: what happens when memory is full

`maxmemory` sets a ceiling. When it is reached, `maxmemory-policy` decides:

| Policy | Behaviour |
| --- | --- |
| `noeviction` (default) | Refuse writes: `OOM command not allowed when used memory > 'maxmemory'.` |
| `allkeys-lru` / `allkeys-lfu` | Delete the least recently / least frequently used key, any key |
| `volatile-lru` / `volatile-lfu` / `volatile-ttl` / `volatile-random` | Same, but only among keys with a TTL |
| `allkeys-random` | Delete random keys |

Rule of thumb: **cache → `allkeys-lru`**; **data you cannot lose → `noeviction`** plus alerts. Details in [Config anatomy](03-config-anatomy.md); practice in [Lab 03](../labs/03-oom-maxmemory/).

## Persistence overview

| Mode | How | Lose on crash | Restart speed |
| --- | --- | --- | --- |
| None | `save ""`, `appendonly no` | Everything | Instant (empty) |
| RDB | Periodic snapshot (`save` rules, `BGSAVE`), forked child writes `dump.rdb` | Since last snapshot (minutes) | Fast |
| AOF | Log of every write, fsync per `appendfsync` | ~1 s with `everysec` | Slower (replay), mitigated by RDB preamble |
| RDB + AOF | Both; AOF is loaded at start | ~1 s | Good |

Persistence protects against restarts, not against losing the machine. For that you need replicas ([usecase 06](../usecases/06-replication-sentinel/)) and off-host backups. See [usecase 02](../usecases/02-persistence/).

## Scaling and availability

| Need | Feature |
| --- | --- |
| A copy of the data, read scaling | **Replication**: `replicaof <primary>` (async) |
| Automatic failover | **Sentinel**: monitors primary + replicas, promotes a replica, tells clients |
| More data / writes than one node | **Cluster**: 16384 hash slots spread over several primaries, each with replicas |

## Key terms

| Term | Meaning |
| --- | --- |
| **key** | Name under which a value is stored (`user:42:profile`) |
| **keyspace** | All keys in one database |
| **TTL** | Time to live: seconds until a key is deleted automatically |
| **eviction** | Redis deleting keys to stay under `maxmemory` |
| **RDB** | Point-in-time snapshot file (`dump.rdb`) |
| **AOF** | Append-only file: log of write commands |
| **primary / replica** | The node that accepts writes / a read-only copy (older docs: master / slave) |
| **Sentinel** | Separate process that watches primaries and performs failover |
| **hash slot** | One of 16384 buckets keys are hashed into in Cluster mode |
| **RESP** | REdis Serialization Protocol: the wire format (`RESP2`, `RESP3`) |
| **pipeline** | Sending many commands without waiting for each reply: fewer round trips |
| **ACL** | Access control lists: users, passwords, allowed commands and keys |
