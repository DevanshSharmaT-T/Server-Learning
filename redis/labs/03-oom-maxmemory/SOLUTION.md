# Solution — Lab 03

## Root cause

```sh
docker compose exec redis redis-cli INFO memory | grep -E 'used_memory_human|maxmemory_human|maxmemory_policy'
```

```
used_memory_human:7.99M
maxmemory_human:8.00M
maxmemory_policy:noeviction
```

Redis reached its `maxmemory` of 8 MB. With `maxmemory-policy noeviction`, Redis never deletes data on its own: once the limit is reached, every command that could add memory (`SET`, `HSET`, `LPUSH`, ...) is rejected:

```
OOM command not allowed when used memory > 'maxmemory'.
```

Reads and `DEL` still work. redis-py raises it as `OutOfMemoryError`, which is what stopped the filler.

`noeviction` is the right default for data you cannot lose. This Redis is a **cache**: every entry can be rebuilt, and dropping the least useful entries is exactly what should happen when it is full.

## Fix

```diff
 # docker-compose.yml
     command:
       - redis-server
       - --maxmemory
       - 8mb
       - --maxmemory-policy
-      - noeviction
+      - allkeys-lru
```

```sh
docker compose up -d          # recreates redis (the cache starts empty) and reruns the filler
docker compose logs filler    # done. ... evicted_keys=...
./verify.sh
```

`allkeys-lfu` passes too.

## The eviction policies

| Policy | Evicts from | Chooses | Use for |
| --- | --- | --- | --- |
| `noeviction` (default) | nothing | rejects writes with `OOM` | Data store, queues: never lose data silently |
| `allkeys-lru` | all keys | least recently used | General cache. The usual choice |
| `allkeys-lfu` | all keys | least frequently used | Cache with a stable set of "hot" keys |
| `allkeys-random` | all keys | random | Every key equally likely to be read |
| `volatile-lru` | keys with a TTL | least recently used | Cache and permanent data mixed in one Redis |
| `volatile-lfu` | keys with a TTL | least frequently used | Same, frequency-based |
| `volatile-random` | keys with a TTL | random | Rare |
| `volatile-ttl` | keys with a TTL | shortest remaining TTL | When the TTL says how valuable a key is |

Why not `volatile-lru` here? The filler sets **no TTL**. `volatile-*` policies only consider keys that have one; with none to choose from they behave like `noeviction`, and you get the same `OOM` error.

LRU and LFU are **approximated**: Redis samples `maxmemory-samples` (default 5) keys and evicts the best candidate among them. Raising it to 10 is closer to true LRU at a little CPU cost.

## Lesson

- `maxmemory` without the right `maxmemory-policy` turns "cache full" into "cache broken". Always set both, deliberately.
- Decide what each Redis is: a **cache** (`allkeys-lru` / `allkeys-lfu`, often no persistence) or a **data store** (`noeviction`, persistence, memory alerts well before the limit). Mixing both in one instance is where `volatile-*` comes in, but separate instances are simpler.
- Watch `evicted_keys` and the hit ratio (`keyspace_hits` / `keyspace_misses` in `INFO stats`). Constant eviction with a poor hit ratio means the cache is too small for its working set: that is when you ask for more memory, with numbers.
- Without any `maxmemory` (the default on 64-bit systems: `0`, no limit), Redis grows until the container's memory limit or the kernel's OOM killer stops it. That is a much worse failure.
