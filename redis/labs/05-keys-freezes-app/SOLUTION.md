# Solution — Lab 05

## Root cause

```sh
docker compose exec redis redis-cli SLOWLOG RESET
curl -s http://localhost:8080/sessions/count
docker compose exec redis redis-cli SLOWLOG GET 1
```

```
1) 1) (integer) 0
   2) (integer) 1766400000           # when
   3) (integer) 41250                # took 41 ms (µs)
   4) 1) "KEYS"
      2) "session:*"
   5) "172.20.0.4:41234"
   6) ""
```

(Exact duration depends on your machine.)

```python
count = len(r.keys("session:*"))
```

- `KEYS pattern` is O(N) in the number of keys in the database. It checks all 200,000 keys and builds a 200,000-element reply **in one go**.
- Redis executes commands on a single thread. While `KEYS` runs, nothing else does: every other client, including the load balancer's `/ping`, waits in line. Tens of milliseconds here; seconds with millions of keys.
- Then the app transfers all 200,000 names over the network just to call `len()` on them.

A bigger server does not fix this. It is an O(N) blocking command on the request path.

## Fix

### Option 1 — `SCAN` (non-blocking, still O(N))

```diff
-    count = len(r.keys("session:*"))
+    # SCAN walks the keyspace in small steps; other clients run in between.
+    count = sum(1 for _ in r.scan_iter(match="session:*", count=1000))
```

`SCAN` returns a cursor and a small batch (about `COUNT` keys checked per call). Each call is short, so `/ping` is no longer blocked. The total work is the same, though: hundreds of round trips for every dashboard view. And `SCAN` gives weak guarantees: a key added or removed during the walk may or may not be counted.

`count=1000` matters: the default (10) means ~20,000 round trips.

### Option 2 — keep an index, ask it (O(1)) ✅

The login service already maintains `sessions:index`, a set of all session ids. Ask Redis for its size:

```diff
-    count = len(r.keys("session:*"))
+    # The login service keeps a SET of session ids: its size is O(1).
+    count = r.scard("sessions:index")
```

```sh
docker compose up -d --build app
./verify.sh
```

This is the real fix: decide which questions you will ask **when you design the keys**, and maintain the structure that answers them (a set, a sorted set, a counter) at write time.

The catch: the index must be kept in sync. Remove the id when a session ends, in the same `MULTI` / pipeline as the `DEL`. If sessions expire through a TTL, a plain set keeps stale ids; use a **sorted set** scored by expiry time and trim it: `ZADD sessions:active <expires_at> <sid>`, `ZREMRANGEBYSCORE sessions:active -inf <now>`, then `ZCARD`.

### Hardening: make `KEYS` impossible

```sh
# Per user, with ACLs (preferred):
ACL SETUSER app -keys
# or block the whole @dangerous category for application users (usecase 05):
user app on >... ~app:* +@read +@write -@dangerous
```

Then any `KEYS` call fails with `NOPERM` in testing, long before it freezes production. (The older `rename-command KEYS ""` in `redis.conf` disables it for everyone, including admins.)

## Lesson

- Redis is fast because each command is small. One O(N) command blocks **every** client for its whole duration: `KEYS`, `FLUSHALL` (without `ASYNC`), `SMEMBERS` / `HGETALL` / `LRANGE 0 -1` on huge collections, `DEL` of a huge key (use `UNLINK`), big Lua scripts.
- Use `SLOWLOG` to find them and `INFO commandstats` to see how often they run. `redis-cli --latency` shows the effect from a client's point of view.
- `SCAN` is for occasional maintenance (migrations, cleanup), not for answering questions on every request. If you need a number or a list often, store it.
