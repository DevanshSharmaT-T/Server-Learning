# Solution — Lab 04

## Root cause

The Redis log says exactly what failed (wording may vary slightly by version):

```sh
docker compose logs redis | grep -iE 'background|failed'
```

```
Failed opening the temp RDB file temp-28.rdb (in server root dir /backups) for saving: Read-only file system
Background saving error
```

The chain of events:

1. `redis.conf` sets `dir /backups`. Redis writes every snapshot there: first `temp-<pid>.rdb`, then renames it to `dump.rdb`.
2. `docker-compose.yml` mounts `./backups:/backups:ro`. Nothing, not even root, can create a file on a read-only mount.
3. `save 10 1` triggers a background save after the writer's first increments. It fails.
4. `stop-writes-on-bgsave-error yes` (the default) makes Redis refuse every write command with `MISCONF ...` until a snapshot succeeds again. Reads keep working, which is why the failure looked partial.

Step 4 is a feature: Redis tells you loudly that your data is no longer being persisted, instead of accepting writes that a restart would lose.

## Fix

Let Redis write where it is designed to write, the named volume at `/data`:

```diff
 # redis.conf
-# "Put the snapshots on the backup disk so the backup job picks them up."
-dir /backups
+dir /data
```

```sh
docker compose up -d --force-recreate redis
./verify.sh
```

`--force-recreate` is needed because `docker-compose.yml` did not change, so a plain `up -d` would keep the old container (a `docker compose restart redis` also re-reads the file).

The `/backups` mount can stay read-only, or go. Backups become a separate step that **copies out** a finished snapshot:

```sh
docker compose exec redis redis-cli BGSAVE
docker compose cp redis:/data/dump.rdb ./backups/dump-$(date +%F).rdb
```

### Why not just remove `:ro`?

Try it: the error changes to `Permission denied` (or Redis may fix the ownership at start, depending on the image version). Redis runs as the unprivileged `redis` user (uid 999) inside the container, while `./backups` on the host belongs to your user or to root. Making it work needs a `chown 999` on a host directory: possible, but you have now coupled the database to the backup disk's permissions and availability. If the backup disk fills up or disconnects, your database stops accepting writes.

### Why not `stop-writes-on-bgsave-error no`?

Writes would succeed, and Redis would silently keep **no** copy on disk. The next restart loses everything since the last good snapshot, which could be days ago. That option exists for setups with external monitoring of `rdb_last_bgsave_status`; it is not a fix.

## Lesson

- `MISCONF` means "my last snapshot failed, so I refuse writes". The cause is always in the Redis log: read-only filesystem, permission denied, disk full, or `fork()` failing for lack of memory (see `vm.overcommit_memory` in [Troubleshooting](../../docs/05-troubleshooting.md)).
- `dir` must be writable by the user Redis runs as, have free space, and be on a volume that survives the container.
- Monitor `rdb_last_bgsave_status` and `rdb_last_bgsave_time_sec` (or `aof_last_write_status`) so you hear about failing persistence before the application does.
- Keep backups as a separate, pull-based job. The database should not depend on the backup target being healthy.
