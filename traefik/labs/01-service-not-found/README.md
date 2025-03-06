# Lab 01 — Service Not Found

**Level:** 🟢 Beginner · **Time:** ~10 min

## Scenario

The team moved to Traefik. A developer added the new `shop` service to `docker-compose.yml` with routing labels for `shop.localhost`, ran `docker compose up -d`, and every request returns `404 page not found`.

"The container is running, the labels are right there, I checked the host name three times."

Security has one requirement: internal tools such as `adminer` (also in this compose file) must never be reachable through Traefik.

## Start

```sh
docker compose up -d
curl -i -H 'Host: shop.localhost' http://localhost:8080/    # 404
./verify.sh                                                 # fails
```

## Your task

Make `./verify.sh` pass. Change only `docker-compose.yml`.

1. `shop.localhost` reaches the `shop` container.
2. `--providers.docker.exposedbydefault=false` stays as it is.
3. `adminer` stays unreachable through Traefik.

## Useful commands

```sh
docker compose ps                                       # is shop running?
docker compose logs traefik
curl -s localhost:8081/api/http/routers | jq '.[].name' # which routers exist?
docker compose up -d                                    # apply docker-compose.yml changes
```

Dashboard: <http://localhost:8081/dashboard/>

## Hints

<details><summary>Hint 1</summary>

Open the dashboard and look at **HTTP → Routers**. Is there a router called `shop@docker`? If Traefik never created it, the rule cannot be the problem.

</details>

<details><summary>Hint 2</summary>

Read the `command:` of the `traefik` service. What does `exposedbydefault=false` mean for a container that has routing labels but nothing else?

</details>

<details><summary>Hint 3</summary>

One label is missing on `shop`. It is not a routing option: it tells the Docker provider to look at the container at all. See [core concepts](../../docs/02-core-concepts.md#exposedbydefault).

</details>

Solution: [SOLUTION.md](SOLUTION.md)
