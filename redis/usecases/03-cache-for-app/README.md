# 03 — Cache for an App

**Level:** 🟡 Intermediate · **Time:** ~25 min

## Goal

Put Redis in front of a slow data source with the **cache-aside** pattern: a Python API answers in ~1 s the first time and in milliseconds after that, until the cache entry expires. The response header `X-Cache: MISS` / `HIT` shows which path was taken.

## Diagram

```
                  ┌───────────────── Compose network ──────────────────┐
 curl :8080 ─────>│ app:8000 ──1. GET cache:product:7──> redis:6379    │
 /products/7      │    │     <─────── hit? return ───────               │
                  │    │                                                │
                  │    └─2. miss: slow_db_lookup() (1 s)               │
                  │      3. SET cache:product:7 <json> EX 30 ──> redis  │
                  └────────────────────────────────────────────────────┘
```

Only the app is published (host port 8080). Redis has no `ports:` at all.

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | `app` (published on 8080) and `redis` (internal only, LRU cache config) |
| `app/app.py` | Flask API: cache-aside with a 30 s TTL, `X-Cache` header, invalidation endpoint |
| `app/Dockerfile` | `python:3.13-alpine`, non-root |
| `app/requirements.txt` | `flask`, `redis` (redis-py) |
| `verify.sh` | MISS then HIT, timing, TTL, invalidation, Redis not published |

## Run

```sh
docker compose up -d --build
curl -i http://localhost:8080/products/7
curl -i http://localhost:8080/products/7
```

```
HTTP/1.1 200 OK
Content-Type: application/json
X-Cache: MISS
...
{"id": 7, "name": "Product 7", "price": 17}

HTTP/1.1 200 OK
Content-Type: application/json
X-Cache: HIT
...
```

Time it:

```sh
curl -o /dev/null -s -w '%{time_total}\n' http://localhost:8080/products/8    # ~1.0
curl -o /dev/null -s -w '%{time_total}\n' http://localhost:8080/products/8    # ~0.005
```

Look at what is in Redis:

```sh
docker compose exec redis redis-cli --scan --pattern 'cache:*'
docker compose exec redis redis-cli GET cache:product:7
docker compose exec redis redis-cli TTL cache:product:7
```

## Walkthrough

### Cache-aside in 10 lines

```python
body = cache.get(key)                       # 1. look in Redis
if body is not None:
    status = "HIT"                          # 2. found: done
else:
    body = json.dumps(slow_db_lookup(id))   # 3. ask the database
    cache.set(key, body, ex=CACHE_TTL)      # 4. remember it for 30 s
```

The application owns the logic; Redis is a dumb key-value store with expiry. The database stays the source of truth.

### Choosing the TTL

| TTL | Effect |
| --- | --- |
| Short (seconds) | Data is almost fresh; more load on the database |
| Long (hours) | Very little database load; users may see stale data |
| None | Never refreshed unless you delete the key. Avoid for caches |

Combine a TTL with **explicit invalidation** when data changes:

```sh
curl -X POST http://localhost:8080/products/7/invalidate
```

The usual order is: write to the database, **then** delete the cache key. The next read repopulates it.

### The client

```python
cache = redis.Redis(host="redis", port=6379, decode_responses=True, socket_timeout=2)
```

- Created **once**, at import. redis-py keeps a connection pool inside; creating a client per request wastes connections.
- `decode_responses=True`: get `str` instead of `bytes`.
- `socket_timeout=2`: a hung Redis makes requests fail fast instead of hanging. The app catches `redis.RedisError` and falls back to the database. A cache outage should make the app **slower**, never **broken**.

### Redis as a pure cache

```yaml
command: [redis-server, --maxmemory, 64mb, --maxmemory-policy, allkeys-lru, --save, "", --appendonly, "no"]
```

| Flag | Why |
| --- | --- |
| `--maxmemory 64mb` | Never grow past 64 MB. Without a limit, a cache grows until the host runs out of RAM |
| `--maxmemory-policy allkeys-lru` | When full, delete the least recently used keys to make room. The default, `noeviction`, rejects writes instead ([Lab 03](../../labs/03-oom-maxmemory/)) |
| `--save ""`, `--appendonly no` | No persistence: a cold cache refills itself from the database |

### Why Redis is not published

The app reaches Redis by service name on the Compose network. Publishing 6379 would let anything that can reach your host talk to Redis directly: read every key, `FLUSHALL`, or abuse `CONFIG SET` to write files to disk. Internet-wide scans for open Redis ports are constant, and unauthenticated Redis servers are a classic entry point for breaches and cryptominers.

## Verify

```sh
./verify.sh
```

## Gotchas

- **Cache stampede.** When a popular key expires, many requests miss at the same moment and all hit the database. Fixes: add random jitter to TTLs, or let one request rebuild while others wait (a lock with `SET key val NX EX 5`).
- **Caching "not found".** If a missing product returns nothing to cache, every request for it goes to the database. Cache negative results too, with a short TTL.
- **Stale after updates.** Forgetting to invalidate means users see old data until the TTL expires. Always have a TTL as the safety net.
- **Serialization.** Redis stores bytes. You choose the format (JSON here). Changing the format later means old cached entries fail to parse: version your keys (`cache:v2:product:7`) or flush on deploy.
- Flask's built-in server prints `WARNING: This is a development server`. Fine for learning; use gunicorn or similar in production.

## Try next

- `docker compose stop redis`, then `curl -i` a product: it still works, slowly, with `X-Cache: ERROR`. Start Redis again.
- Change `CACHE_TTL` to `5` in `docker-compose.yml`, `docker compose up -d`, and watch hits turn into misses after 5 s.
- `docker compose exec redis redis-cli INFO stats | grep keyspace_` shows `keyspace_hits` and `keyspace_misses`: your hit ratio.
- Store the product as a hash (`HSET`) instead of a JSON string and return only one field.

## Clean up

```sh
docker compose down
docker image rm learn-redis/03-app
```
