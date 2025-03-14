"""Cache warmer: writes KEY_COUNT rendered product pages into the cache.

Exits 0 when every write succeeded, 1 on the first Redis error.
"""
import os
import sys

import redis

KEY_COUNT = int(os.environ.get("KEY_COUNT", "20000"))
VALUE = "x" * int(os.environ.get("VALUE_BYTES", "1000"))  # ~1 KB "rendered page"

r = redis.Redis(host=os.environ.get("REDIS_HOST", "redis"), decode_responses=True)

print(f"filler: writing {KEY_COUNT} keys of {len(VALUE)} bytes (~{KEY_COUNT * len(VALUE) // 1_000_000} MB)")
for i in range(KEY_COUNT):
    try:
        # No TTL: entries stay until Redis needs the room.
        r.set(f"cache:page:{i}", VALUE)
    except redis.RedisError as e:
        print(f"filler: FAILED at key {i}: {type(e).__name__}: {e}")
        sys.exit(1)
    if i and i % 5000 == 0:
        print(f"filler: {i} keys written")

info = r.info("memory")
stats = r.info("stats")
print(f"filler: done. used_memory_human={info['used_memory_human']} "
      f"maxmemory_human={info['maxmemory_human']} evicted_keys={stats['evicted_keys']}")
