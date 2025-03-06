# Lab 03 — Prefix Not Stripped

**Level:** 🟡 Intermediate · **Time:** ~15 min

## Scenario

The users API was moved behind Traefik under `/users-api/`. Its own routes are `/users`, `/users/42`, and so on. Since the move, every call returns `404` from the API itself.

The developer insists the path rewriting is configured: "the `users-strip` middleware is right there in the labels, and it even shows up in the dashboard."

The backend here is `whoami`, which always answers 200 and prints the request it received. Read its output as "what the real API would have seen".

## Start

```sh
docker compose up -d
curl http://localhost:8080/users-api/users/42
./verify.sh       # fails
```

## Your task

Make `./verify.sh` pass. Change only `docker-compose.yml`.

| Client requests | Backend must receive |
| --- | --- |
| `/users-api/users/42` | `/users/42` |
| `/users-api/users?page=2` | `/users?page=2` |
| `/users-api` | `/` |
| any of the above | header `X-Forwarded-Prefix: /users-api` |

## Useful commands

```sh
curl -s localhost:8081/api/http/routers/users@docker | jq
curl -s localhost:8081/api/http/middlewares | jq '.[] | {name, usedBy}'
docker compose up -d                                   # apply docker-compose.yml changes
```

Dashboard: <http://localhost:8081/dashboard/> → click the `users@docker` router and look at its middleware list.

## Hints

<details><summary>Hint 1</summary>

Look at the `GET` line in the response. Which path does the backend receive? Then compare the `users@docker` router with the `users-strip@docker` middleware in the dashboard.

</details>

<details><summary>Hint 2</summary>

A middleware definition alone does nothing. It is only applied to requests of routers that list it. Is `users-strip` used by any router? (The API's `usedBy` field tells you.)

</details>

<details><summary>Hint 3</summary>

You need one more label, on the router: `traefik.http.routers.<router>.middlewares=<middleware>`. See [usecase 03](../../usecases/03-middlewares/#define-then-attach).

</details>

Solution: [SOLUTION.md](SOLUTION.md)
