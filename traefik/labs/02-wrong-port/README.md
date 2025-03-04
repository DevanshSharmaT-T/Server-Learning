# Lab 02 — Wrong Port

**Level:** 🟡 Intermediate · **Time:** ~15 min

## Scenario

The `app` team released a new version that listens on port `9000` instead of `8080`. They updated the `command`, added `9000` to `expose`, and deployed. Since then `http://app.localhost:8080` returns `502 Bad Gateway`.

"Traefik is broken, the app is definitely up: the logs say it's listening on 9000."

## Start

```sh
docker compose up -d
curl -i -H 'Host: app.localhost' http://localhost:8080/    # 502
./verify.sh                                                # fails
```

## Your task

Make `./verify.sh` pass. Change only `docker-compose.yml`, and do not change the app's `command` (it really listens on 9000).

1. Requests to `app.localhost` reach the app.
2. Traefik's choice of port no longer depends on guessing.
3. The app stays unpublished on the host.

## Useful commands

```sh
docker compose logs app                                         # what does the app listen on?
docker compose logs traefik                                     # access log: which backend URL was used?
curl -s localhost:8081/api/http/services | jq '.[] | {name, servers: .loadBalancer.servers}'
docker inspect $(docker compose ps -q app) --format '{{json .Config.ExposedPorts}}'
docker compose exec traefik wget -qO- http://app:9000/          # test from inside Traefik's container
docker compose up -d                                            # apply docker-compose.yml changes
```

Dashboard: <http://localhost:8081/dashboard/> → **HTTP → Services**.

## Hints

<details><summary>Hint 1</summary>

The router exists and matches (otherwise you would get `404`, not `502`). So the problem is between Traefik and the app. Look at the service in the API: which URL, and especially which port, is Traefik using?

</details>

<details><summary>Hint 2</summary>

No label tells Traefik which port to use, so it guesses from the container's **exposed** ports. How many ports does the container expose (look at `docker inspect`, not just the compose file), and which one does Traefik pick when there are several? See [core concepts](../../docs/02-core-concepts.md#what-traefik-reads-from-a-container).

</details>

<details><summary>Hint 3</summary>

Removing the old `8080` from `expose` is not enough on its own: the image itself also declares a port. The reliable fix is a `traefik.http.services.<name>.loadbalancer.server.port` label.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
