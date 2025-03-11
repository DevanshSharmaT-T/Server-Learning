# Lab 01 — NOAUTH Authentication Required

**Level:** 🟢 Beginner · **Time:** ~10 min

## Scenario

Security asked the team to put a password on Redis. Ops added `--requirepass` and redeployed. Since then the visit counter page only shows an error, and the developer says "I didn't touch the app."

## Start

```sh
docker compose up -d --build
curl -i http://localhost:8080      # 500
./verify.sh                        # fails
```

## Your task

Make `./verify.sh` pass:

1. The app counts visits again.
2. Redis still requires the **same** password. Do not remove or change `--requirepass`.
3. Redis stays unpublished.

You may change `docker-compose.yml`. The app code already supports a password; you should not need to edit it.

## Useful commands

```sh
curl http://localhost:8080
docker compose exec redis redis-cli PING                                       # what an anonymous client sees
docker compose exec redis redis-cli -a lab-only-s3cret --no-auth-warning PING  # with the password
docker compose exec app printenv | grep REDIS                                  # what the app was given
docker compose up -d                                                           # apply docker-compose.yml changes
```

## Hints

<details><summary>Hint 1</summary>

Read the error in the response body. Then run `PING` with `redis-cli` with and without `-a`. Which one matches the app's situation?

</details>

<details><summary>Hint 2</summary>

Open `app/app.py`. Where does the app get its Redis password from? Is that set in `docker-compose.yml`?

</details>

<details><summary>Hint 3</summary>

Add the missing variable under the `app` service's `environment:`. `docker compose up -d` recreates the app with the new environment; no rebuild needed.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
