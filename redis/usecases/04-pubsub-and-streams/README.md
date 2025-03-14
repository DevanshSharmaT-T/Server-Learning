# 04 — Pub/Sub and Streams

**Level:** 🟡 Intermediate · **Time:** ~30 min

## Goal

Send messages between services through Redis in two ways and see the difference: **Pub/Sub** (`PUBLISH` / `SUBSCRIBE`, fire-and-forget) and **Streams** with a consumer group (`XADD` / `XREADGROUP` / `XACK`, stored and acknowledged).

## Diagram

```
                       ┌──────────────── redis ────────────────┐
           ┌─XADD─────>│ stream "orders"  [id1][id2][id3]...   │──XREADGROUP──>┐
 producer ─┤           │   group "billing": cursor + pending   │<──XACK────────┤ consumer
           └─PUBLISH──>│ channel "notifications" (not stored)  │──if listening─>┘
                       └───────────────────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | `redis`, a long-running `consumer`, a one-shot `producer` |
| `app/producer.py` | Sends 20 orders: `XADD` to the stream **and** `PUBLISH` to the channel, then exits |
| `app/consumer.py` | Creates group `billing`, reads with `XREADGROUP`, `XACK`s each entry; a thread prints Pub/Sub messages |
| `app/Dockerfile`, `app/requirements.txt` | One image for both programs (`python:3.13-alpine` + redis-py) |
| `verify.sh` | Stream length, group exists, nothing pending, consumer log, subscriber count |

## Run

```sh
docker compose up -d --build
docker compose logs -f consumer producer
```

```
consumer-1  | consumer: created group billing
consumer-1  | consumer 3f2a...: waiting for orders
producer-1  | producer: XADD 1766400000123-0 {'item': 'mouse', 'qty': 2, ...}  |  PUBLISH reached 1 subscriber(s)
consumer-1  | pubsub: new order 1766400000123-0: mouse
consumer-1  | consumer 3f2a...: processed 1766400000123-0 {'item': 'mouse', 'qty': '2', ...}
```

`Ctrl+C` stops following the logs, not the containers.

## Walkthrough

### Pub/Sub: a radio broadcast

```python
r.publish("notifications", "new order ...")       # producer
pubsub.subscribe("notifications")                  # consumer
for message in pubsub.listen(): ...
```

- Redis pushes the message to everyone subscribed **at that moment**, then forgets it.
- `PUBLISH` returns the number of receivers. `0` means the message went nowhere.
- No history, no acknowledgement, no retry. A subscriber that is down, restarting, or too slow misses messages.
- Good for: live notifications, cache-invalidation broadcasts, chat typing indicators. Anything where a lost message is harmless.

### Streams: an append-only log

```python
entry_id = r.xadd("orders", {"item": "mouse", "qty": 2}, maxlen=10000, approximate=True)
```

- Each entry gets an ID `<milliseconds>-<sequence>` and is **stored** in the stream until trimmed.
- `MAXLEN ~ 10000` caps the length; `~` lets Redis trim in efficient chunks.
- Anyone can read the whole history with `XRANGE orders - +`.

### Consumer groups: a work queue on top of a stream

```python
r.xgroup_create("orders", "billing", id="0", mkstream=True)
r.xreadgroup("billing", "consumer-a", {"orders": ">"}, count=10, block=5000)
r.xack("orders", "billing", entry_id)
```

| Concept | Meaning |
| --- | --- |
| Group | A named cursor on the stream (`last-delivered-id`) shared by several consumers. Each entry goes to **one** consumer of the group |
| `>` | "Give me entries never delivered to this group" |
| `0` (as read ID) | "Give me **my** entries that I received but never acknowledged" |
| PEL | Pending Entries List: delivered but not yet `XACK`ed. Survives consumer crashes |
| `XACK` | "Done": removes the entry from the PEL |
| `XAUTOCLAIM` | Take over entries pending too long on a dead consumer |

Several groups can read the same stream independently: add a `shipping` group and it gets every order too, with its own cursor.

### Inspect it

```sh
docker compose exec redis redis-cli XLEN orders
docker compose exec redis redis-cli XRANGE orders - + COUNT 3
docker compose exec redis redis-cli XINFO GROUPS orders
docker compose exec redis redis-cli XPENDING orders billing
docker compose exec redis redis-cli PUBSUB NUMSUB notifications
```

### See the difference: stop the consumer

```sh
docker compose stop consumer
docker compose up -d --no-deps producer   # 20 more orders while nobody listens
docker compose logs producer | tail -3    # "PUBLISH reached 0 subscriber(s)"
docker compose start consumer
docker compose logs -f consumer
```

The consumer processes all 20 missed orders from the stream (the group remembered where it stopped), but prints **no** `pubsub:` lines for them. Those messages are gone.

| | Pub/Sub | Streams + consumer group |
| --- | --- | --- |
| Stored | No | Yes, until trimmed |
| Consumer offline | Messages lost | Read later |
| Acknowledgement | No | `XACK`, pending list |
| Fan-out | Every subscriber gets every message | Every **group** gets every entry; inside a group, each entry goes to one consumer |
| Use for | Live notifications | Jobs, events, anything that must not be lost |

## Verify

```sh
./verify.sh
```

It waits for the producer to finish, then checks the stream, the group, the pending count and the consumer logs.

## Gotchas

- `XREADGROUP` with `>` never re-delivers. If a consumer crashes before `XACK`, the entry sits in the PEL. On restart, read with ID `0` first (as `consumer.py` does), or let another consumer `XAUTOCLAIM` it.
- `XACK` after the work is done, not before. Acknowledging first turns "at least once" into "at most once".
- Processing must be idempotent: after a crash between the work and the `XACK`, the entry is processed twice.
- Streams live in memory like every other key. Without `MAXLEN` / `MINID` trimming they grow forever.
- Pub/Sub messages are not stored, so they are not persisted to RDB/AOF either. In Redis Cluster, use sharded Pub/Sub (`SPUBLISH` / `SSUBSCRIBE`) to avoid broadcasting every message to every node.
- A subscribed connection can only run subscribe-related commands. That is why redis-py gives Pub/Sub its own connection.

## Try next

- Scale consumers: `docker compose up -d --scale consumer=3`, run the producer again, and see the orders spread across three consumer names in the logs.
- Add a second group in the CLI: `XGROUP CREATE orders shipping 0`, then `XREADGROUP GROUP shipping cli COUNT 5 STREAMS orders >`. It gets all orders from the start.
- Leave an entry pending: `docker compose stop consumer`, then in `redis-cli`: `XADD orders * item test qty 1`, `XREADGROUP GROUP billing ghost COUNT 1 STREAMS orders >` and **no** `XACK`. `XPENDING orders billing` now shows 1 entry owned by `ghost`; `XAUTOCLAIM orders billing cli 0 0` hands it to `cli`. (`verify.sh` fails until it is acknowledged.)
- Subscribe from the CLI in a second terminal: `docker compose exec redis redis-cli SUBSCRIBE notifications`, then rerun the producer.

## Clean up

```sh
docker compose down
docker image rm learn-redis/04-consumer learn-redis/04-producer
```
