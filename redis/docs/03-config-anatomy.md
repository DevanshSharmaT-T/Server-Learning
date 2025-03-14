# Config Anatomy

Redis reads one config file, given as the first argument: `redis-server /path/to/redis.conf`. Every setting has a built-in default, so a config only needs the lines you want to change. Any setting can also be passed as a flag (`redis-server --maxmemory 64mb`), and most can be changed at runtime with `CONFIG SET`.

A minimal, complete config for a persistent, password-protected Redis on a private network:

```
# --- Network ---------------------------------------------------------
# All interfaces (fine in a container); on a real server: a private IP.
bind * -::*
port 6379
# Refuse remote clients if the default user has no password.
protected-mode yes
# Never close idle clients (0 = off); detect dead peers every 300 s.
timeout 0
tcp-keepalive 300

# --- Security --------------------------------------------------------
# Or, for several users: aclfile /etc/redis/users.acl
requirepass change-me-long-and-random

# --- Memory ----------------------------------------------------------
# A data store: refuse writes when full. For a cache: allkeys-lru.
maxmemory 512mb
maxmemory-policy noeviction

# --- Persistence -----------------------------------------------------
dir /data
save 3600 1 300 100 60 10000
appendonly yes
appendfsync everysec

# --- Diagnostics -----------------------------------------------------
loglevel notice
# Microseconds.
slowlog-log-slower-than 10000
# Milliseconds.
latency-monitor-threshold 100
```

## Structure

- One directive per line: `name value [value ...]`. Comments are whole lines starting with `#`; there are **no** end-of-line comments (`maxmemory 1gb # note` is an error).
- Units: `1k` = 1000, `1kb` = 1024, `1m` = 1,000,000, `1mb` = 1,048,576, `1gb` likewise. Case-insensitive.
- `include /path/other.conf` pulls in another file. The **last** occurrence of a directive wins.
- Strings with spaces go in quotes: `save ""` (an empty value disables RDB).
- The full reference is the self-documented [`redis.conf`](https://github.com/redis/redis/blob/unstable/redis.conf) in the source tree: every directive with a long comment. Read it once.

## Network

| Directive | Default | Purpose |
| --- | --- | --- |
| `bind` | `* -::*` | Addresses to listen on. `-` prefix = "skip if unavailable". The shipped `redis.conf` uses `127.0.0.1 -::1` (local only) |
| `port` | `6379` | TCP port. `0` disables TCP (unix socket only) |
| `protected-mode` | `yes` (`no` in the Docker image) | With no password on `default`, refuse clients that are not on loopback |
| `unixsocket` | unset | Path of a Unix socket, faster for same-host clients |
| `timeout` | `0` | Close clients idle for N seconds |
| `maxclients` | `10000` | Max simultaneous connections |
| `tls-port`, `tls-cert-file`, ... | unset | Native TLS |

**`bind` + `protected-mode` are the first line of defense.** Never bind a passwordless Redis to a public interface. In Docker, the equivalent is "never `ports:` Redis unless you mean it".

## Memory: `maxmemory` and `maxmemory-policy`

```
maxmemory 512mb
maxmemory-policy allkeys-lru
maxmemory-samples 5
```

`maxmemory 0` (the default on 64-bit) means "no limit": Redis grows until the OS or the container limit kills it. Leave headroom: forks for snapshots, client buffers, and fragmentation all need RAM beyond `maxmemory`.

| `maxmemory-policy` | Evicts from | Picks | Typical use |
| --- | --- | --- | --- |
| `noeviction` (default) | nothing | rejects writes with `OOM` | Primary data store, queues |
| `allkeys-lru` | all keys | least recently used | **Caches** (the usual choice) |
| `allkeys-lfu` | all keys | least frequently used | Caches with stable hot keys |
| `allkeys-random` | all keys | random | Uniform access patterns |
| `volatile-lru` | keys with TTL | least recently used | Cache + permanent data in one instance |
| `volatile-lfu` | keys with TTL | least frequently used | Same |
| `volatile-random` | keys with TTL | random | Rare |
| `volatile-ttl` | keys with TTL | soonest to expire | TTL reflects value |

`volatile-*` policies with no TTL'd keys behave like `noeviction`. LRU/LFU are approximations over `maxmemory-samples` random keys.

## Security: `requirepass` and ACL

```
# Password for the "default" user.
requirepass change-me
```

Clients then `AUTH change-me` (or `AUTH default change-me`). Since Redis 6, the full system is **ACL users**:

```
# in redis.conf...
user default off
user app on >app-password ~app:* +@read +@write -@dangerous

# ...or, better, in a separate file (no comments allowed in that file):
aclfile /etc/redis/users.acl
```

Use either `user` lines in `redis.conf` **or** `aclfile`, not both. Rules are explained in [usecase 05](../usecases/05-auth-and-acl/). Runtime: `ACL SETUSER`, `ACL LIST`, `ACL SAVE` (to the aclfile), `ACL LOAD`, `ACL LOG`.

Old configs disable commands with `rename-command FLUSHALL ""`. ACLs (`-flushall`, `-@dangerous`) do the same per user and are the modern way.

## Persistence: `save`, `appendonly`, `dir`

| Directive | Default | Purpose |
| --- | --- | --- |
| `dir` | current directory (`/data` in Docker) | Where `dump.rdb` and `appendonlydir/` go. Must be writable |
| `save <sec> <changes> ...` | `3600 1 300 100 60 10000` | RDB snapshot rules. `save ""` disables |
| `dbfilename` | `dump.rdb` | RDB file name |
| `stop-writes-on-bgsave-error` | `yes` | Refuse writes (`MISCONF`) when a snapshot fails |
| `rdbcompression` | `yes` | LZF-compress strings in the RDB |
| `appendonly` | `no` | Enable the AOF |
| `appendfsync` | `everysec` | `always` / `everysec` / `no` |
| `appenddirname` | `appendonlydir` | AOF directory (Redis 7+) |
| `auto-aof-rewrite-percentage` / `-min-size` | `100` / `64mb` | When to rewrite the AOF automatically |
| `aof-use-rdb-preamble` | `yes` | AOF base file in RDB format: faster loading |

## Replication

| Directive | Purpose |
| --- | --- |
| `replicaof <host> <port>` | Make this node a replica |
| `masterauth <password>` / `masteruser <user>` | Credentials the replica uses on the primary |
| `replica-read-only yes` | Replicas reject writes (default) |
| `repl-backlog-size 1mb` | Buffer that allows partial resync after short disconnects. Raise it on busy primaries |
| `min-replicas-to-write` / `min-replicas-max-lag` | Primary refuses writes when too few healthy replicas |
| `replica-announce-ip` / `-port` | Address to advertise (NAT, Docker) |

## Diagnostics and limits

| Directive | Default | Purpose |
| --- | --- | --- |
| `loglevel` | `notice` | `debug`, `verbose`, `notice`, `warning` |
| `logfile` | `""` (stdout) | Log file path. Keep stdout in Docker |
| `slowlog-log-slower-than` | `10000` µs | Record commands slower than this in `SLOWLOG` |
| `slowlog-max-len` | `128` | Entries kept |
| `latency-monitor-threshold` | `0` (off) | Record latency events over N ms (`LATENCY LATEST`) |
| `client-output-buffer-limit` | per class | Disconnect slow consumers (Pub/Sub, replicas) whose buffers grow too large |
| `databases` | `16` | Number of `SELECT`able databases |

## Changing config at runtime: `CONFIG GET / SET / REWRITE`

```sh
redis-cli CONFIG GET 'maxmemory*'           # glob patterns work (quote them for the shell)
redis-cli CONFIG SET maxmemory 1gb          # takes effect immediately
redis-cli CONFIG SET maxmemory-policy allkeys-lru
redis-cli CONFIG REWRITE                    # write the running config back to redis.conf
```

- `CONFIG SET` changes only the running process. After a restart, the file wins again, unless you `CONFIG REWRITE`.
- `CONFIG REWRITE` needs Redis to have been started **with** a config file, and that file must be writable. In this repo config files are mounted `:ro`, so edit the file in git and restart instead.
- A few settings (e.g. `daemonize`, `databases`) cannot be changed at runtime.
- `CONFIG` is in `@admin` and `@dangerous`: application users should not have it. An attacker with `CONFIG SET dir` + `CONFIG SET dbfilename` + `SAVE` can write files on the server.

## Validate config

Redis has no `-t` "test config" switch. Start it and see whether it complains:

```sh
docker run --rm -v "$PWD/redis.conf:/usr/local/etc/redis/redis.conf:ro" redis:8-alpine \
  redis-server /usr/local/etc/redis/redis.conf
```

An invalid line stops startup with a precise message (abridged):

```
*** FATAL CONFIG FILE ERROR (Redis 8.x.x) ***
Reading the configuration file, at line 12
>>> 'maxmemory-policy allkeys-lur'
argument(s) must be one of the following: volatile-lru, volatile-lfu, ...
```

Then confirm what is actually running:

```sh
docker compose exec redis redis-cli INFO server | grep config_file
docker compose exec redis redis-cli CONFIG GET '*' | less
```
