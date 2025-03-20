# Lab 02 — Data Lost on Recreate

**Level:** 🟡 Intermediate · **Time:** ~15 min

## Scenario

The notes service has been running for a week. This morning someone deployed a small config change with `docker compose down && docker compose up -d`. Every note is gone.

"Impossible," says the developer, "I gave it a volume. Look, it's right there in `docker-compose.yml`."

## Start

```sh
docker compose up -d --build
curl -X POST --data 'buy milk' http://localhost:8080/notes
curl http://localhost:8080/notes            # buy milk
docker compose down && docker compose up -d
curl http://localhost:8080/notes            # empty
./verify.sh                                 # fails
```

## Your task

Make `./verify.sh` pass: notes must survive `docker compose down` followed by `docker compose up -d`. Change only `docker-compose.yml`.

`verify.sh` saves a note, runs `down` and `up -d` itself (never with `-v`), then looks for the note.

## Useful commands

```sh
docker compose logs app                                         # the app says where it stores notes
docker compose exec app env                                     # the app's environment variables
docker inspect -f '{{json .Mounts}}' $(docker compose ps -q app) # what is mounted, and where
docker compose exec app ls -la /app/data                        # what is in the volume?
docker diff $(docker compose ps -q app)                         # files changed in the container's own writable layer
docker volume ls
```

## Hints

<details><summary>Hint 1</summary>

A volume only protects the files written **under the path it is mounted at**. Everything else lands in the container's writable layer, which is deleted with the container. Is the volume empty?

</details>

<details><summary>Hint 2</summary>

Where does the app actually write? The first line of `docker compose logs app` tells you, and so does the `DATA_DIR` environment variable (set in the `Dockerfile`). `docker diff` shows the notes file appearing **outside** the volume.

</details>

<details><summary>Hint 3</summary>

In `volume-name:/path`, the part after the colon is a path **inside the container**, and it must be exactly the directory the app writes to.

If the app crashes with `Permission denied` after your change, the volume was created earlier while mounted at the wrong path. This lab's volume has no data worth keeping, so `docker compose down -v` (which deletes it) and `docker compose up -d` give you a fresh one.

</details>

Solution: [SOLUTION.md](SOLUTION.md)

## Clean up

This **deletes the notes volume** and its data (fine for a lab):

```sh
docker compose down -v
docker image rm learn-docker/lab02-app
```
