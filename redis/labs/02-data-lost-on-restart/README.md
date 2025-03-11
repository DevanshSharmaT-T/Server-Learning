# Lab 02 — Data Lost on Restart

**Level:** 🟢 Beginner · **Time:** ~15 min

## Scenario

The shop keeps its shopping carts and last orders in Redis. Last night someone ran a routine redeploy (`docker compose down && docker compose up -d`). This morning every cart is empty.

The config has a comment: *"Redis is fast because it's in memory, so let's turn off disk writes."*

## Start

```sh
docker compose up -d
docker compose exec redis redis-cli SET cart:42 "3 items"
docker compose down && docker compose up -d
docker compose exec redis redis-cli GET cart:42      # (nil)
./verify.sh                                         # fails
```

## Your task

Make `./verify.sh` pass: a key must survive `docker compose down` followed by `docker compose up -d` (never `down -v`, which deletes volumes on purpose).

- Turn persistence on (AOF, RDB, or both: your choice, but justify it).
- Store Redis's data directory `/data` in a **named** volume.

Change only `docker-compose.yml`.

## Useful commands

```sh
docker compose exec redis redis-cli CONFIG GET save
docker compose exec redis redis-cli CONFIG GET appendonly
docker compose exec redis redis-cli INFO persistence
docker compose exec redis ls -la /data
docker volume ls
docker inspect -f '{{json .Mounts}}' $(docker compose ps -q redis)
```

## Hints

<details><summary>Hint 1</summary>

`--save ""` disables RDB snapshots. `--appendonly no` disables the AOF. With both off, Redis never writes your data to disk. What happens to memory when a process stops?

</details>

<details><summary>Hint 2</summary>

Even with persistence on, where do the files go? `/data` is declared as a `VOLUME` in the image. Without a `volumes:` entry, Docker creates an **anonymous** volume, and `docker compose down` + `up` gives the new container a new, empty one.

</details>

<details><summary>Hint 3</summary>

Two changes: the `command:` (for example `--appendonly yes`) and a `volumes:` entry `redis-data:/data` plus a top-level `volumes:` section declaring `redis-data`. Usecase 02 has a complete example.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
