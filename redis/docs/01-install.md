# Install

## Docker (used in this repo)

```sh
docker pull redis:8-alpine
```

| Tag | Meaning |
| --- | --- |
| `redis:8` | Latest Redis 8.x, Debian base |
| `redis:8-alpine` | Latest Redis 8.x, Alpine base (small image, used here) |
| `redis:8.x.y-alpine` | Pinned exact version: use in production so upgrades are deliberate |
| `redis:7.4-alpine` | Previous major, if an app is not ready for 8 |

The image contains `redis-server`, `redis-cli`, `redis-sentinel` and `redis-benchmark`. It starts **without** a config file (built-in defaults); usecases mount their own `redis.conf` or pass flags.

Things the official image does for you:

| Behaviour | Why it matters |
| --- | --- |
| Working directory and `VOLUME` is `/data` | `dump.rdb` and `appendonlydir/` land there. Give it a named volume |
| Redis runs as user `redis` (uid 999), not root | `dir` must be writable by that user ([Lab 04](../labs/04-misconf-cant-persist/)) |
| Protected mode is off by default | Docker already isolates the port; publishing it with `-p` makes it reachable without a password. Do not do that |

### Redis or Valkey?

In 2024 Redis changed its license (7.4) and the Linux Foundation forked Redis 7.2 as **Valkey** (BSD licensed). Redis 8 (2025) added the open-source **AGPLv3** as a license option again. Both are maintained and speak the same protocol; commands, `redis.conf` and clients in this repo work with either.

| | Redis 8 | Valkey 8 |
| --- | --- | --- |
| Image | `redis:8-alpine` | `valkey/valkey:8-alpine` |
| Binaries | `redis-server`, `redis-cli` | `valkey-server`, `valkey-cli` (with `redis-*` compatibility names) |
| License | AGPLv3 / RSALv2 / SSPLv1 (your choice) | BSD-3-Clause |
| Extras | JSON, search, time series, probabilistic types, vector sets built in | Core data types; modules separately |

To try Valkey in any usecase, swap the image. If the `command:` calls `redis-server`, switch it to `valkey-server` in case your image version lacks the compatibility link.

Many Linux distributions now ship Valkey instead of Redis.

## Native install (for reference)

### Debian / Ubuntu

```sh
sudo apt update
sudo apt install redis-server         # distro version, may be older
sudo systemctl enable --now redis-server
```

For the latest Redis, add the official repository from <https://packages.redis.io> (instructions on redis.io). Or install `valkey` where the distro provides it.

### RHEL / Fedora

```sh
sudo dnf install valkey               # recent Fedora/RHEL ship Valkey
sudo systemctl enable --now valkey
```

### macOS

```sh
brew install redis                    # or: brew install valkey
brew services start redis
```

## Check it works

```sh
redis-server --version
redis-cli ping                        # PONG
redis-cli INFO server | head -5
```

In Docker:

```sh
docker run --rm redis:8-alpine redis-server --version
docker run --rm -d --name redis redis:8-alpine
docker exec -it redis redis-cli ping
docker rm -f redis
```

## Important paths and ports

Native packages (Debian layout). In Docker, everything is in `/data` unless you mount a config.

| Path / port | Purpose |
| --- | --- |
| `/etc/redis/redis.conf` | Main config (Debian/Ubuntu package) |
| `/var/lib/redis/` | Data dir: `dump.rdb`, `appendonlydir/` (Docker: `/data`) |
| `/var/log/redis/redis-server.log` | Log file (Docker: stdout, `docker compose logs redis`) |
| `6379/tcp` | Client port |
| `26379/tcp` | Sentinel |
| `16379/tcp` | Cluster bus (client port + 10000) |
