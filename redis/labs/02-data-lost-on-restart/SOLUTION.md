# Solution — Lab 02

## Root cause

Two independent problems, and both must be fixed:

1. **No persistence.** `--save ""` turns off RDB snapshots and `--appendonly no` turns off the AOF. Redis only ever held the data in RAM. When the container stopped, the process ended and the data was gone.

   ```sh
   docker compose exec redis redis-cli INFO persistence | grep -E 'aof_enabled|rdb_last_save_time|rdb_changes_since_last_save'
   ```

   `aof_enabled:0` and a growing `rdb_changes_since_last_save` mean nothing is being written to disk.

2. **No named volume.** Even with persistence on, the files land in `/data`, which is only an anonymous volume (from the image's `VOLUME /data`). `docker compose down` removes the container; the next `up` creates a new container with a new, empty anonymous volume. The old one is left behind, orphaned, in `docker volume ls`.

Fixing only (1) passes a `docker compose restart` test but still loses everything on `down` + `up`. Fixing only (2) gives you an empty, persistent directory.

## Fix

```diff
 # docker-compose.yml
 services:
   redis:
     image: redis:8-alpine
-    # "Redis is fast because it's in memory, so let's turn off disk writes."
-    command: ["redis-server", "--save", "", "--appendonly", "no"]
+    # AOF: log every write, fsync once per second. RDB default rules stay on
+    # as well, which gives compact dump.rdb files for backups.
+    command: ["redis-server", "--appendonly", "yes"]
+    volumes:
+      - redis-data:/data
     healthcheck:
       ...
     restart: unless-stopped
+
+volumes:
+  redis-data:
```

```sh
docker compose up -d
./verify.sh
```

### AOF, RDB, or both?

| Choice | Loses on a crash | Notes |
| --- | --- | --- |
| RDB only (default `save` rules) | Up to the last snapshot: minutes | Smallest files, fastest restart; a clean `down` still saves on shutdown |
| AOF `everysec` | About 1 second | Larger files, rewritten in the background |
| Both (this fix) | About 1 second | AOF is used at start; RDB files are handy for backups |

For carts and orders, losing minutes is not acceptable: use AOF.

## Lesson

- Redis is in-memory **with optional persistence**. Whether data survives a restart is a configuration choice, and `--save "" --appendonly no` is the "pure cache" configuration.
- In Docker, persistence needs two things: Redis writing files, **and** those files living in a named volume (or a bind mount) that outlives the container.
- Test redeploys the way they happen in production (`down` + `up`, image upgrades), not only with `restart`.
- Even with persistence, one volume on one disk is one copy. Back up `dump.rdb` regularly (see [Operations](../../docs/04-operations.md)).
