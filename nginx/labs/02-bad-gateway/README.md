# Lab 02 — 502 Bad Gateway

**Level:** 🟡 Intermediate · **Time:** ~15 min

## Scenario

A new service was deployed behind Nginx. The developer says "the app works, I tested it on port 5000." Users only see `502 Bad Gateway`.

Security also flagged that the app is reachable directly from outside, bypassing Nginx.

## Start

```sh
docker compose up -d
curl -i http://localhost:8080      # 502
curl http://localhost:5000         # works?!
./verify.sh                        # fails
```

## Your task

Make `./verify.sh` pass:

1. Requests through Nginx reach the app.
2. The app is only reachable through Nginx.

You may change `nginx.conf` and `docker-compose.yml`. Do not change the app's `command`.

## Useful commands

```sh
docker compose logs nginx
docker compose exec nginx wget -qO- http://app:5000/     # test from inside Nginx's container
docker compose exec nginx nginx -t && docker compose exec nginx nginx -s reload
docker compose up -d                                     # apply docker-compose.yml changes
```

## Hints

<details><summary>Hint 1</summary>

Read Nginx's error log. Which address and port is it trying to connect to?

</details>

<details><summary>Hint 2</summary>

`proxy_pass http://app;` with no port means port 80. What port does the app listen on inside its container?

</details>

<details><summary>Hint 3</summary>

Containers on the same Compose network can reach each other's container ports directly. `ports:` only publishes a port on the **host**.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
