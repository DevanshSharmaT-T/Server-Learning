"""Simulates the login service: SESSION_COUNT logged-in users.

For every session it writes:
  session:<id>        the session itself (a string)
  sessions:index      a SET of all session ids (the login service has always
                      maintained it for the admin tools)

Idempotent: does nothing if the data is already there.
"""
import os

import redis

SESSION_COUNT = int(os.environ.get("SESSION_COUNT", "200000"))
BATCH = 5000

r = redis.Redis(host=os.environ.get("REDIS_HOST", "redis"), decode_responses=True)

if r.scard("sessions:index") >= SESSION_COUNT:
    print(f"seed: {SESSION_COUNT} sessions already present, nothing to do")
    raise SystemExit(0)

print(f"seed: writing {SESSION_COUNT} sessions...")
# A pipeline sends many commands in one round trip: 200k writes in seconds.
pipe = r.pipeline(transaction=False)
for i in range(SESSION_COUNT):
    sid = f"{i:06d}"
    pipe.set(f"session:{sid}", f"user:{i % 50000}")
    pipe.sadd("sessions:index", sid)
    if (i + 1) % BATCH == 0:
        pipe.execute()
pipe.execute()
print(f"seed: done, dbsize={r.dbsize()}")
