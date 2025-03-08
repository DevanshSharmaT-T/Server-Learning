# 01 — Your First Redis

**Level:** 🟢 Beginner · **Time:** ~20 min

## Goal

Start a Redis server, talk to it with `redis-cli`, and use each of the five core data types plus key expiry (`EXPIRE` / `TTL`).

## Diagram

```
 your terminal                      ┌─ container redis ───────────────┐
 docker compose exec redis ────────>│ redis-cli ──TCP──> redis-server │
                    redis-cli       │            :6379   (in memory)  │
                                    └─────────────────────────────────┘
```

Nothing is published on the host. `docker compose exec` runs `redis-cli` **inside** the container, where it reaches the server on `127.0.0.1:6379`.

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | One `redis:8-alpine` service with a health check |
| `verify.sh` | Seeds the dataset below and checks types, values and TTLs |

## Run

```sh
docker compose up -d
docker compose exec redis redis-cli
```

You get a prompt:

```
127.0.0.1:6379> PING
PONG
```

Type the commands below at that prompt. `HELP <command>` shows the syntax of any command; the Tab key completes command names. Leave with `exit` or `Ctrl+D`.

## Walkthrough

### Keys and strings

Every piece of data in Redis lives under a **key**. The value's type is decided by the first command that writes it.

```
127.0.0.1:6379> SET greeting "hello redis"
OK
127.0.0.1:6379> GET greeting
"hello redis"
127.0.0.1:6379> INCRBY page:views 3
(integer) 3
127.0.0.1:6379> INCR page:views
(integer) 4
```

- Strings hold text, numbers, or any bytes (JSON, a serialized object, an image), up to 512 MB.
- `INCR` / `INCRBY` are **atomic**: two clients incrementing at the same moment never lose an update. This is why Redis is popular for counters and rate limits.
- `page:views` did not exist: `INCRBY` treats a missing key as `0`.

### Key naming

There are no tables or folders, just one flat keyspace per database. The convention is `object-type:id:field`, separated by colons:

```
user:42:profile
session:abc
cache:product:17
```

Colons mean nothing to Redis; they make keys readable and let tools such as Redis Insight group them as a tree.

### Hashes: an object with fields

```
127.0.0.1:6379> HSET user:42:profile name Ada lang en
(integer) 2
127.0.0.1:6379> HGET user:42:profile name
"Ada"
127.0.0.1:6379> HGETALL user:42:profile
1) "name"
2) "Ada"
3) "lang"
4) "en"
```

Use a hash when you would otherwise store a small JSON object but need to read or update single fields.

### Lists: ordered, push/pop at both ends

```
127.0.0.1:6379> RPUSH queue:emails welcome reset-password newsletter
(integer) 3
127.0.0.1:6379> LRANGE queue:emails 0 -1
1) "welcome"
2) "reset-password"
3) "newsletter"
127.0.0.1:6379> LPOP queue:emails
"welcome"
```

`RPUSH` + `LPOP` is a simple FIFO queue. `BLPOP` waits for an item instead of returning nothing. For a queue that must not lose messages, use a stream (usecase 04).

### Sets: unique members, no order

```
127.0.0.1:6379> SADD tags:post:1 redis cache database redis
(integer) 3
127.0.0.1:6379> SISMEMBER tags:post:1 redis
(integer) 1
127.0.0.1:6379> SMEMBERS tags:post:1
```

The duplicate `redis` was ignored: 3 members added, not 4. `SINTER`, `SUNION`, `SDIFF` combine sets.

### Sorted sets: members ranked by a score

```
127.0.0.1:6379> ZADD leaderboard 100 alice 250 bob 175 carol
(integer) 3
127.0.0.1:6379> ZREVRANGE leaderboard 0 2 WITHSCORES
1) "bob"
2) "250"
3) "carol"
4) "175"
5) "alice"
6) "100"
127.0.0.1:6379> ZINCRBY leaderboard 200 alice
"300"
```

Leaderboards, priority queues, "top N", and time-ordered indexes (score = Unix timestamp).

### Expiry: `EXPIRE` and `TTL`

```
127.0.0.1:6379> SET session:abc user42 EX 60
OK
127.0.0.1:6379> TTL session:abc
(integer) 58
127.0.0.1:6379> TTL greeting
(integer) -1
127.0.0.1:6379> TTL does-not-exist
(integer) -2
```

| `TTL` reply | Meaning |
| --- | --- |
| positive number | Seconds left before the key is deleted |
| `-1` | Key exists and never expires |
| `-2` | Key does not exist |

Other ways to set an expiry: `EXPIRE key 60` on an existing key, `SET key value PX 1500` (milliseconds), `PERSIST key` removes it. Overwriting a key with `SET` **clears** its TTL unless you pass `KEEPTTL`.

### Look around

```
127.0.0.1:6379> TYPE leaderboard
zset
127.0.0.1:6379> DBSIZE
(integer) 7
127.0.0.1:6379> SCAN 0 MATCH user:* COUNT 100
127.0.0.1:6379> INFO keyspace
```

`SCAN` walks the keyspace in small steps. Avoid `KEYS *` on real servers: it blocks Redis until it has checked every key ([Lab 05](../../labs/05-keys-freezes-app/)).

## Verify

```sh
./verify.sh
```

It seeds the same keys as above (deleting them first, so it can run again) and checks each type, value and TTL. Commands can also run without the interactive prompt:

```sh
docker compose exec redis redis-cli GET greeting
```

## Gotchas

- Commands are case-insensitive (`get` = `GET`); **keys are case-sensitive** (`User:1` ≠ `user:1`).
- Using a command for the wrong type fails: `LPUSH greeting x` returns `WRONGTYPE Operation against a key holding the wrong kind of value`.
- When the last item of a list, set, hash or sorted set is removed, the key itself disappears.
- Redis works in memory. This usecase has no named volume on purpose, so `docker compose down` throws the data away. (A `restart` may keep it, thanks to default snapshots into an anonymous volume; usecase 02 explains exactly when data survives.)
- `redis-cli` output looks different when piped (`docker compose exec -T ...`): no `(integer)` or quotes. Scripts like `verify.sh` rely on that raw format.

## Try next

- `MSET a 1 b 2 c 3` then `MGET a b c`: several keys in one round trip.
- `SET lock:job1 me NX EX 10` twice in a row: the second returns `(nil)`. That is the basis of a simple lock.
- Open a second terminal with `docker compose exec redis redis-cli MONITOR` and watch every command arrive while you type in the first (never on a busy production server).
- `OBJECT ENCODING user:42:profile`: small hashes use a compact `listpack` encoding.

## Clean up

```sh
docker compose down
```
