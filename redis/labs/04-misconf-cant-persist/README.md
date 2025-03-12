# Lab 04 — MISCONF: Redis Can't Persist

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Scenario

To make backups easier, someone changed Redis to write its snapshots straight onto the "backup disk", mounted at `/backups`. They also made that mount read-only, "so nothing can tamper with the backups".

Ten seconds after the deploy, the application starts failing on **every write**. Reads still work.

## Start

```sh
docker compose up -d
sleep 15
docker compose logs writer | tail -3
./verify.sh                          # fails
```

```
MISCONF Redis is configured to save RDB snapshots, but it's currently unable to persist to disk. Commands that may modify the data set are disabled, because this instance is configured to report errors during writes if RDB snapshotting fails (stop-writes-on-bgsave-error option). Please check the Redis logs for details about the RDB error.
```

## Your task

Make `./verify.sh` pass:

1. `BGSAVE` succeeds and writes are accepted again.
2. The snapshot is written to a writable volume (or bind mount) that outlives the container.

Constraints: do **not** disable snapshots (`save ""`) and do **not** set `stop-writes-on-bgsave-error no`. Those hide the problem instead of fixing it.

You may change `redis.conf` and `docker-compose.yml`.

## Useful commands

```sh
docker compose logs redis | tail -20                               # the real error is here
docker compose exec redis redis-cli INFO persistence | grep -E 'rdb_last_bgsave_status|rdb_changes_since_last_save'
docker compose exec redis redis-cli CONFIG GET dir
docker compose exec redis redis-cli BGSAVE
docker compose exec redis ps -o user,comm                          # which user runs redis-server?
docker compose exec redis sh -c 'ls -ld /data /backups; touch /backups/x'
docker compose up -d --force-recreate redis                        # apply redis.conf / compose changes
```

## Hints

<details><summary>Hint 1</summary>

`MISCONF` is only the messenger. Redis tells you the real reason in its **log**: look for `Background saving error` and the line just before it.

</details>

<details><summary>Hint 2</summary>

The RDB file is written into the directory set by `dir`. Which directory is that, and how is it mounted? Can the Redis process create a file there?

</details>

<details><summary>Hint 3</summary>

Redis already has a perfectly good writable named volume at `/data`. Point `dir` there. Backups are a separate job: copy `dump.rdb` **out** of Redis, rather than letting Redis write onto the backup disk.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
