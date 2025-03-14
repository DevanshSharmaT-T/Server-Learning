# Redis

> In-memory data store used as a cache, session store, message broker and fast database for small, hot data.

## What is it?

Redis is a server that keeps a big dictionary **in memory**. Applications connect over TCP and send short commands: `SET user:42:name Ada`, `GET user:42:name`, `INCR page:views`. Because everything is in RAM, each command takes microseconds and one small server handles hundreds of thousands of them per second.

Unlike a plain key-value cache, the values have **types**: strings, hashes (objects with fields), lists, sets, sorted sets (ranked by a score), and streams (append-only logs). Each type comes with atomic commands, so a leaderboard is one `ZINCRBY`, a queue is `LPUSH` / `BRPOP`, and a rate limiter is `INCR` + `EXPIRE`. Keys can expire on their own after a TTL.

Memory is the primary home of the data. Persistence to disk (RDB snapshots, AOF log) is optional and exists so data survives a restart. Replication, Sentinel and Cluster add copies, automatic failover and sharding.

**Licensing note:** Redis 7.4 moved to source-available licenses, and the Linux Foundation forked Redis 7.2 as [Valkey](https://valkey.io/). Redis 8 is open source again under AGPLv3 (as one of three license options). This repo uses `redis:8-alpine`; `valkey/valkey:8-alpine` is a drop-in alternative for everything here. See [Install](docs/01-install.md#redis-or-valkey).

## Why use it?

- **Cache** slow database queries or API responses ([usecase 03](usecases/03-cache-for-app/))
- **Sessions** and short-lived tokens, with automatic expiry
- **Counters and rate limits**: atomic `INCR`, no race conditions
- **Leaderboards and rankings** with sorted sets
- **Queues and events** between services: lists, Pub/Sub, streams with consumer groups ([usecase 04](usecases/04-pubsub-and-streams/))
- **Locks and deduplication**: `SET key value NX EX 10`
- It is everywhere: almost every web stack has a Redis next to its database

## When NOT to use it

- As the **only** copy of important data. Use a relational database (for example PostgreSQL, not in this repo yet) as the source of truth, with Redis in front of it.
- For data bigger than the RAM you are willing to pay for, or mostly cold data.
- For complex queries, joins, or reporting. Redis answers the questions you designed the keys for, nothing else.
- For a pure, simple, multi-threaded string cache with no persistence: Memcached is simpler and scales across cores.
- For a durable, high-volume event log with long retention and replay: a dedicated log/broker such as Kafka fits better than Redis streams.

New to containers? Start with [docker/](../docker/).

## 5-minute quick start

```sh
docker run --rm -d --name redis redis:8-alpine
docker exec -it redis redis-cli
```

At the `127.0.0.1:6379>` prompt:

```
PING
SET greeting "hello redis"
GET greeting
INCR visits
INCR visits
SET session:abc user42 EX 30
TTL session:abc
exit
```

`PONG`, `OK`, `"hello redis"`, `1`, `2`, `OK`, then the seconds left before `session:abc` disappears. Stop and remove it with `docker stop redis`.

No `-p 6379:6379` on purpose: a Redis port published without a password is a classic way to get breached.

## Learning path

| Step | Read / run | Level |
| --- | --- | --- |
| 1 | [Install](docs/01-install.md) | 🟢 |
| 2 | [Core concepts](docs/02-core-concepts.md) | 🟢 |
| 3 | [Usecase 01 — Your first Redis](usecases/01-first-redis/) | 🟢 |
| 4 | [Config anatomy](docs/03-config-anatomy.md) | 🟢 |
| 5 | [Usecase 02 — Persistence: RDB and AOF](usecases/02-persistence/) | 🟢 |
| 6 | [Lab 02 — Data lost on restart](labs/02-data-lost-on-restart/) | 🟢 |
| 7 | [Usecase 03 — Cache for an app](usecases/03-cache-for-app/) | 🟡 |
| 8 | [Lab 01 — NOAUTH](labs/01-noauth/) | 🟢 |
| 9 | [Lab 03 — OOM: cache full](labs/03-oom-maxmemory/) | 🟡 |
| 10 | [Operations](docs/04-operations.md) | 🟡 |
| 11 | [Lab 04 — MISCONF: can't persist](labs/04-misconf-cant-persist/) | 🟡 |
| 12 | [Usecase 04 — Pub/Sub and streams](usecases/04-pubsub-and-streams/) | 🟡 |
| 13 | [Usecase 05 — Authentication and ACLs](usecases/05-auth-and-acl/) | 🟡 |
| 14 | [Lab 05 — KEYS freezes the app](labs/05-keys-freezes-app/) | 🔴 |
| 15 | [Usecase 06 — Replication and Sentinel](usecases/06-replication-sentinel/) | 🔴 |
| 16 | [Usecase 07 — Cluster (optional, heavy)](usecases/07-cluster/) | 🔴 |
| 17 | [Troubleshooting](docs/05-troubleshooting.md) | 🔴 |

## Usecases

| # | Usecase | Level |
| --- | --- | --- |
| 01 | [Your first Redis](usecases/01-first-redis/) | 🟢 |
| 02 | [Persistence: RDB and AOF](usecases/02-persistence/) | 🟢 |
| 03 | [Cache for an app](usecases/03-cache-for-app/) | 🟡 |
| 04 | [Pub/Sub and streams](usecases/04-pubsub-and-streams/) | 🟡 |
| 05 | [Authentication and ACLs](usecases/05-auth-and-acl/) | 🟡 |
| 06 | [Replication and Sentinel](usecases/06-replication-sentinel/) | 🔴 |
| 07 | [Cluster (optional, heavy)](usecases/07-cluster/) | 🔴 |

Planned: TLS, rate limiter and distributed lock patterns, Lua scripts and functions, Redis Insight / monitoring with Prometheus, backups to object storage, Valkey side by side.

## Labs

| # | Lab | Level |
| --- | --- | --- |
| 01 | [NOAUTH Authentication required](labs/01-noauth/) | 🟢 |
| 02 | [Data lost on restart](labs/02-data-lost-on-restart/) | 🟢 |
| 03 | [OOM: cache full](labs/03-oom-maxmemory/) | 🟡 |
| 04 | [MISCONF: Redis can't persist](labs/04-misconf-cant-persist/) | 🟡 |
| 05 | [KEYS freezes the app](labs/05-keys-freezes-app/) | 🔴 |

Every image built in this section is named `learn-redis/...`, so you can list and remove them all at once:

```sh
docker images --filter reference='learn-redis/*'
docker image rm $(docker images -q --filter reference='learn-redis/*')
```

See also: [cheatsheet](cheatsheet.md) · [resources](resources.md)
