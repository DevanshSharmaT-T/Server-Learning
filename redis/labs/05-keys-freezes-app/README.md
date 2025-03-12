# Lab 05 — KEYS Freezes the App

**Level:** 🔴 Advanced · **Time:** ~30 min

## Scenario

The session store has grown to 200,000 logged-in users. Every time someone opens the admin dashboard, the load balancer's health checks (`/ping`) time out for a moment and the whole site stutters. "Redis is slow," says the on-call engineer. "Can we get a bigger server?"

The dashboard shows one number: how many sessions are active.

## Start

```sh
docker compose up -d --build        # the seed job takes a few seconds
curl http://localhost:8080/sessions/count
curl http://localhost:8080/ping
./verify.sh                         # fails
```

Make the stutter visible. In one terminal, hammer `/ping` and print only slow answers:

```sh
while true; do curl -s -o /dev/null -w '%{time_total}\n' http://localhost:8080/ping; done | awk '$1 > 0.01'
```

In another, open the dashboard a few times:

```sh
for i in 1 2 3 4 5; do curl -s http://localhost:8080/sessions/count; echo; done
```

## Your task

Make `./verify.sh` pass:

1. `/sessions/count` still returns the correct number (`200000`).
2. The app no longer uses the `KEYS` command (in the code **and** in the running container).

Change only `app/app.py` (and rebuild: `docker compose up -d --build app`). Do not change the seed data.

## Useful commands

```sh
docker compose exec redis redis-cli SLOWLOG GET 5          # slowest recent commands, with duration in µs
docker compose exec redis redis-cli SLOWLOG RESET
docker compose exec redis redis-cli INFO commandstats      # calls and µs per command
docker compose exec redis redis-cli CONFIG RESETSTAT       # zero those counters
docker compose exec redis redis-cli --latency              # live latency, Ctrl+C to stop
docker compose exec redis redis-cli DBSIZE
docker compose exec redis redis-cli TYPE sessions:index
```

## Hints

<details><summary>Hint 1</summary>

Run `SLOWLOG RESET`, call `/sessions/count`, then `SLOWLOG GET 5`. Which command shows up, and how many microseconds did it take?

</details>

<details><summary>Hint 2</summary>

Redis executes commands one at a time. `KEYS session:*` checks **every key** in the database before it replies, and every other client, including `/ping`, waits. `SCAN` does the same walk in small steps, letting other commands run in between. redis-py has `scan_iter(match=..., count=...)`.

</details>

<details><summary>Hint 3</summary>

Is walking 200,000 keys the right way to get a count at all? Look at what the seed job (the "login service") writes besides `session:<id>`: `TYPE sessions:index`. Which command returns the size of a set in O(1)?

</details>

Solution: [SOLUTION.md](SOLUTION.md)
