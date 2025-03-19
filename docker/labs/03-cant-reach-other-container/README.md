# Lab 03 — Can't Reach the Other Container

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Scenario

The web front end calls an internal API. On the developer's laptop, the API ran directly on the host and everything worked. Now both run in Docker Compose and the front end only shows `502`.

"The API is definitely up," says the developer. "`curl localhost:5000` works fine from my machine."

## Start

```sh
docker compose up -d --build
curl -i http://localhost:8080      # 502: web: could not reach the API ...
curl http://localhost:5000         # the API answers from the host?!
./verify.sh                        # fails
```

## Your task

Make `./verify.sh` pass: requests to the web front end on port 8080 must show the API's answer. Change only `docker-compose.yml`, and do not use `network_mode` tricks (`host`, `service:...`) to get around the problem.

## Useful commands

```sh
docker compose logs web                                   # the exact error from web's point of view
docker compose exec web printenv API_URL
docker compose exec web python -c "import socket; print(socket.gethostbyname('api'))"   # can web resolve "api"?
docker network ls
docker network inspect learn-docker-lab03_backend -f '{{range .Containers}}{{.Name}} {{end}}'
docker compose up -d                                      # apply docker-compose.yml changes
```

## Hints

<details><summary>Hint 1</summary>

Every container has its own network stack, including its own `localhost`. From inside the `web` container, what is listening on `localhost:5000`? (Why does `curl localhost:5000` work from your host, then? Look at the API's `ports:`.)

</details>

<details><summary>Hint 2</summary>

Containers in a Compose project reach each other by **service name** and the **container** port. Fix `API_URL` and read the new error in `docker compose logs web`: it changes from "Connection refused" to a name resolution error. That is the second problem.

</details>

<details><summary>Hint 3</summary>

Service names only resolve between containers that share at least one network. Which networks is `web` on, and which is `api` on?

</details>

Solution: [SOLUTION.md](SOLUTION.md)

## Clean up

```sh
docker compose down
docker image rm learn-docker/lab03-web
```
