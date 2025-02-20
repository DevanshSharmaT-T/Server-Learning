# Lab 02 — Path Not Stripped

**Level:** 🟡 Intermediate · **Time:** ~15 min

## Scenario

The users API was moved behind the main Caddy under `/api`. Its own routes are `/users`, `/users/42`, and so on; it knows nothing about `/api`.

Since the change, every API call from the frontend gets the string `frontend` back instead of JSON. The developer swears the route is in the Caddyfile.

The backend here is `whoami`, which always answers 200 and prints the request it received. Read its output as "what the real API would have seen".

## Start

```sh
docker compose up -d
curl http://localhost:8080/api/users/42      # "frontend"?!
./verify.sh                                  # fails
```

## Your task

Make `./verify.sh` pass. Change only the `Caddyfile`.

| Client requests | Must be answered by | Backend must receive |
| --- | --- | --- |
| `/api/users/42` | users API | `/users/42` |
| `/api/users?page=2` | users API | `/users?page=2` |
| `/`, `/about` | frontend | (not proxied) |

## Useful commands

```sh
docker compose exec -w /etc/caddy caddy caddy reload
docker compose exec caddy caddy adapt --config /etc/caddy/Caddyfile --pretty   # see the JSON routes
docker compose logs caddy
```

## Hints

<details><summary>Hint 1</summary>

There are two problems, and you will only see the second after fixing the first. Look at the `GET` line in the response after each change.

</details>

<details><summary>Hint 2</summary>

In Caddy, the path matcher `/api` matches the path `/api` and nothing else. See [matchers](../../docs/03-config-anatomy.md#matchers).

</details>

<details><summary>Hint 3</summary>

`handle` routes a request but leaves the path alone. Caddy has a sibling directive that does the same routing **and** removes the matched prefix. See [handle_path](../../docs/03-config-anatomy.md#handle_path-handle--strip-the-prefix).

</details>

Solution: [SOLUTION.md](SOLUTION.md)
