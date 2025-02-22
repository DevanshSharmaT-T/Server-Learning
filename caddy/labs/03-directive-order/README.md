# Lab 03 — Directive Order

**Level:** 🟡 Intermediate · **Time:** ~15 min

## Scenario

Security asked for random URLs (`/wp-login.php`, `/.env`, ...) to get a clean `404 not found` instead of whatever they got before. One line was added at the bottom of the Caddyfile and deployed.

Since then, the health check still passes, so the load balancer thinks everything is fine. But every API call returns `404 not found`.

"It can't be my line," says the author. "It is the last line in the file. `reverse_proxy` comes first."

## Start

```sh
docker compose up -d
curl -i http://localhost:8080/healthz      # ok
curl -i http://localhost:8080/api/users    # 404 not found?!
./verify.sh                                # fails
```

## Your task

Make `./verify.sh` pass. Change only the `Caddyfile`.

| Request | Expected |
| --- | --- |
| `/healthz` | `200`, body `ok` |
| `/api/users` | Proxied to the app, which receives `/api/users` (no prefix stripping here) |
| anything else | `404`, body `not found` |

## Useful commands

```sh
docker compose exec -w /etc/caddy caddy caddy reload
docker compose exec caddy caddy adapt --config /etc/caddy/Caddyfile --pretty   # the routes Caddy really runs, in order
```

## Hints

<details><summary>Hint 1</summary>

Run the `caddy adapt` command above and read the `routes` array from top to bottom. That is the real order. Is it the order of the lines in your file?

</details>

<details><summary>Hint 2</summary>

Caddy sorts directives into a built-in order before running them. Find `respond` and `reverse_proxy` in the [directive order](../../docs/03-config-anatomy.md#directive-order-the-file-order-does-not-decide). Then look at which `respond` has no matcher.

</details>

<details><summary>Hint 3</summary>

You need "this, else that, else 404". Caddy has a directive that makes blocks mutually exclusive, with a matcher-less block as the fallback.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
