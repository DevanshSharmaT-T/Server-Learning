"""Producer: creates ORDER_COUNT orders, then exits.

Each order is sent two ways, so you can compare them:
  - XADD to the stream "orders"        -> stored, delivered even if nobody listens now
  - PUBLISH to the channel "notifications" -> fire-and-forget, lost if nobody listens
"""
import os
import random
import time

import redis

ORDER_COUNT = int(os.environ.get("ORDER_COUNT", "20"))
INTERVAL = float(os.environ.get("INTERVAL", "0.5"))  # seconds between orders
ITEMS = ["keyboard", "mouse", "monitor", "cable", "laptop"]

r = redis.Redis(host=os.environ.get("REDIS_HOST", "redis"), decode_responses=True)

print(f"producer: sending {ORDER_COUNT} orders", flush=True)
for n in range(1, ORDER_COUNT + 1):
    order = {"item": random.choice(ITEMS), "qty": random.randint(1, 3), "ts": int(time.time())}

    # Stream: Redis assigns an ID like "1766400000000-0" (ms timestamp + sequence).
    # MAXLEN ~ 10000 keeps the stream from growing forever ("~" = approximately,
    # which is much cheaper than an exact trim).
    entry_id = r.xadd("orders", order, maxlen=10000, approximate=True)

    # Pub/Sub: returns how many subscribers received the message right now.
    receivers = r.publish("notifications", f"new order {entry_id}: {order['item']}")

    print(f"producer: XADD {entry_id} {order}  |  PUBLISH reached {receivers} subscriber(s)", flush=True)
    time.sleep(INTERVAL)

print("producer: done", flush=True)
