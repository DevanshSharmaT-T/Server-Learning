# Lab 03 — Wrong Path at Backend

**Level:** 🟡 Intermediate · **Time:** ~15 min

## Scenario

The users API was moved behind the main Nginx under `/users-api/`. Its own routes are `/users`, `/users/42`, and so on. Every request now returns 404 from the API, and its logs show links built with the wrong domain.

The backend here is `whoami`, which always answers 200 and prints the request it received. Read its output as "what the real API would have seen".

## Start

```sh
docker compose up -d
curl http://localhost:8080/users-api/users/42
./verify.sh       # fails
```

## Your task

Make `./verify.sh` pass. Change only `nginx.conf`.

| Client requests | Backend must receive |
| --- | --- |
| `/users-api/users/42` | `/users/42` |
| `/users-api/users?page=2` | `/users?page=2` |
| any, `Host: localhost:8080` | `Host: localhost` |

## Useful commands

```sh
docker compose exec nginx nginx -t && docker compose exec nginx nginx -s reload
```

## Hints

<details><summary>Hint 1</summary>

Look at the `GET` line and the `Host:` line in the response. Compare with the table.

</details>

<details><summary>Hint 2</summary>

`proxy_pass http://users-api;` and `proxy_pass http://users-api/;` behave differently. See [troubleshooting](../../docs/05-troubleshooting.md#backend-sees-the-wrong-path).

</details>

<details><summary>Hint 3</summary>

By default Nginx sends the host name from `proxy_pass` as the `Host` header. Which variable holds the host the client asked for?

</details>

Solution: [SOLUTION.md](SOLUTION.md)
