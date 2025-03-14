"""Consumer: reads orders from a stream with a consumer group, and listens
to the "notifications" Pub/Sub channel in a background thread.

Stream + consumer group = reliable work queue:
  XREADGROUP  get entries nobody in the group has received yet
  XACK        tell Redis "done", which removes the entry from the pending list
Entries read but never acknowledged stay in the Pending Entries List (PEL)
and can be re-read after a crash.
"""
import os
import socket
import threading

import redis

STREAM = "orders"
GROUP = "billing"
CONSUMER = os.environ.get("CONSUMER_NAME", socket.gethostname())

# protocol=2 pins the RESP2 reply shapes used below ([stream, [(id, fields)]]).
r = redis.Redis(host=os.environ.get("REDIS_HOST", "redis"), decode_responses=True, protocol=2)


def listen_notifications() -> None:
    """Pub/Sub: only receives messages published while we are subscribed."""
    pubsub = r.pubsub(ignore_subscribe_messages=True)
    pubsub.subscribe("notifications")
    for message in pubsub.listen():
        print(f"pubsub: {message['data']}", flush=True)


def ensure_group() -> None:
    """Create the consumer group once. id="0" = start from the very first entry,
    so orders produced before the consumer existed are still processed.
    mkstream=True creates the stream if the producer has not run yet."""
    try:
        r.xgroup_create(STREAM, GROUP, id="0", mkstream=True)
        print(f"consumer: created group {GROUP}", flush=True)
    except redis.ResponseError as e:
        if "BUSYGROUP" not in str(e):  # "group already exists" is fine
            raise


def process(entry_id: str, fields: dict) -> None:
    # Real work would go here (charge a card, send an email, ...).
    print(f"consumer {CONSUMER}: processed {entry_id} {fields}", flush=True)
    r.xack(STREAM, GROUP, entry_id)


def main() -> None:
    ensure_group()
    threading.Thread(target=listen_notifications, daemon=True).start()

    # First: entries this consumer received before but never acknowledged
    # (it crashed mid-work). ID "0" means "my pending entries".
    for _stream, entries in r.xreadgroup(GROUP, CONSUMER, {STREAM: "0"}) or []:
        for entry_id, fields in entries:
            process(entry_id, fields)

    # Then: new entries. ">" means "never delivered to anyone in this group".
    # block=5000 waits up to 5 s for something to arrive instead of busy-looping.
    print(f"consumer {CONSUMER}: waiting for orders", flush=True)
    while True:
        for _stream, entries in r.xreadgroup(GROUP, CONSUMER, {STREAM: ">"}, count=10, block=5000) or []:
            for entry_id, fields in entries:
                process(entry_id, fields)


if __name__ == "__main__":
    main()
