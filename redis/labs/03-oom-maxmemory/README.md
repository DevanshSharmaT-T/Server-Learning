# Lab 03 — OOM: Cache Full

**Level:** 🟡 Intermediate · **Time:** ~15 min

## Scenario

A cache warmer pre-renders product pages into Redis every night. The cache has a strict 8 MB memory budget. Last night the job died half way, and since then the shop's cache writes fail too.

Ops: "The 8 MB limit is not negotiable. A cache is supposed to throw old stuff away, isn't it?"

## Start

```sh
docker compose up -d --build
docker compose logs filler           # FAILED at key ...
./verify.sh                          # fails
```

See it from the CLI:

```sh
docker compose exec redis redis-cli SET one-more-page x
```

```
(error) OOM command not allowed when used memory > 'maxmemory'.
```

## Your task

Make `./verify.sh` pass: the filler must write all its keys successfully, with Redis making room by dropping old entries.

Constraints:

- Do **not** raise `maxmemory`. It stays `8mb`.
- Do not change the filler.

Change only the `redis` service in `docker-compose.yml`.

## Useful commands

```sh
docker compose exec redis redis-cli INFO memory | grep -E 'used_memory_human|maxmemory_human|maxmemory_policy'
docker compose exec redis redis-cli INFO stats | grep evicted_keys
docker compose exec redis redis-cli CONFIG GET maxmemory-policy
docker compose exec redis redis-cli DBSIZE
docker compose run --rm filler          # run the warmer again
docker compose up -d                    # apply docker-compose.yml changes
```

## Hints

<details><summary>Hint 1</summary>

`maxmemory` is only half of the story. The other half decides **what Redis does** when the limit is reached. What is it set to here?

</details>

<details><summary>Hint 2</summary>

`noeviction` (the default) means "never delete anything; refuse writes instead". That is right for a database, wrong for a cache. Look at the other `maxmemory-policy` values in [Config anatomy](../../docs/03-config-anatomy.md).

</details>

<details><summary>Hint 3</summary>

The filler writes keys **without a TTL**. Which policies can evict keys that have no TTL? Among those, pick one that keeps recently or frequently used pages.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
