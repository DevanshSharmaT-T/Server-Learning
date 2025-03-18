# Lab 01 — Container Exits Immediately

**Level:** 🟢 Beginner · **Time:** ~15 min

## Scenario

A teammate containerized the greeting service. "It builds fine and starts without errors," they say. But nothing answers on port 8080, and `docker compose ps` shows no running container. There are no error messages anywhere, at first.

## Start

```sh
docker compose up -d --build
docker compose ps          # nothing running
docker compose ps -a       # there it is: Exited (...)
./verify.sh                # fails
```

## Your task

Make `./verify.sh` pass. You may change `Dockerfile`, `start.sh` and `docker-compose.yml`. Do not change `app.py`.

After every change, rebuild and recreate:

```sh
docker compose up -d --build
```

## Useful commands

```sh
docker compose ps -a                                # STATUS column: Exited (N) = exit code N
docker compose logs app                             # what the container printed before it stopped
docker inspect -f '{{.State.ExitCode}}' $(docker compose ps -aq app)
docker compose run --rm app sh                      # a shell in the same image, to experiment
```

`docker compose exec` does not work here: it needs a running container. `run --rm` starts a fresh, throw-away one from the same service definition. Inside it, run `sh /app/start.sh` yourself and watch what happens.

Exit codes in short: `0` = the main process finished without error, `1` = the application reported an error, `126`/`127` = the command could not be run / was not found, `137` = killed. The full table is in [troubleshooting](../../docs/05-troubleshooting.md#container-exits-immediately).

## Hints

<details><summary>Hint 1</summary>

The first exit code is `0`: from Docker's point of view, the container did its job and finished. A container lives exactly as long as its **main process** (PID 1). Which process is PID 1 here, and when does it end?

</details>

<details><summary>Hint 2</summary>

Look at the last lines of `start.sh`. What does the `&` do to `python3 app.py`, and what does the script do right after? A shell command that replaces the shell with another program, instead of starting a child, is `exec`.

</details>

<details><summary>Hint 3</summary>

There is a second problem that only shows up once the first is fixed: the exit code changes to `1`, and now `docker compose logs app` has an error message. It tells you exactly which setting is missing. Settings like that belong in `environment:` in `docker-compose.yml`.

</details>

Solution: [SOLUTION.md](SOLUTION.md)

## Clean up

```sh
docker compose down
docker image rm learn-docker/lab01-app
```
