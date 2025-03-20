# Operations

Day-to-day commands for running, inspecting, limiting and cleaning up containers, first with plain `docker`, then with Compose (which is what the rest of this repo uses).

## Container lifecycle

```
            docker create        docker start           docker stop / process exits
  image ──────────────> created ─────────────> running ───────────────────────────> exited
     └────────── docker run (= create + start) ──┘   ▲                                │
                                                     └──────── docker start ──────────┘
                                                                                      │
                                                                           docker rm  ▼
                                                                                   (gone)
```

| Action | Command | Notes |
| --- | --- | --- |
| Run in background | `docker run -d --name web -p 8080:80 nginx:stable-alpine` | `-d` detaches; `--name` gives a stable name instead of a random one |
| Run once, auto-delete | `docker run --rm alpine:3.20 echo hi` | `--rm` removes the container when it exits |
| Interactive shell | `docker run --rm -it alpine:3.20 sh` | `-i` keeps stdin open, `-t` allocates a terminal |
| Stop gracefully | `docker stop web` | Sends `SIGTERM` (or the image's `STOPSIGNAL`), waits 10s, then `SIGKILL`. `-t 30` to wait longer. |
| Kill now | `docker kill web` | `SIGKILL` immediately |
| Start again | `docker start web` | Same container, same writable layer |
| Restart | `docker restart web` | stop + start |
| Remove | `docker rm web` | Must be stopped first, or use `docker rm -f web` |

## Looking at containers

| Command | Shows |
| --- | --- |
| `docker ps` | Running containers: ID, image, command, status, ports, name |
| `docker ps -a` | Also stopped ones, with exit codes: `Exited (137) 5 minutes ago` |
| `docker logs web` | Everything the main process wrote to stdout and stderr |
| `docker logs -f --tail 50 web` | Follow, starting from the last 50 lines |
| `docker logs --since 10m -t web` | Last 10 minutes, with timestamps |
| `docker exec -it web sh` | Shell inside a **running** container (`bash` if the image has it) |
| `docker exec web cat /etc/nginx/conf.d/default.conf` | Run one command inside |
| `docker top web` | Processes inside the container, as the host sees them |
| `docker stats` | Live CPU, memory, network and disk I/O per container. `--no-stream` for a single snapshot. |
| `docker port web` | Which host ports map to which container ports |
| `docker diff web` | Files added (`A`), changed (`C`) or deleted (`D`) in the writable layer. Shows what you would lose on `docker rm`. |
| `docker inspect web` | Everything: config, state, mounts, networks, IPs, health, as JSON |

### `docker inspect` with `-f`

`inspect` prints a lot. Extract one field with a Go template:

```sh
docker inspect -f '{{.State.Status}} exit={{.State.ExitCode}} oom={{.State.OOMKilled}}' web
docker inspect -f '{{.State.Health.Status}}' web          # only if the image has a HEALTHCHECK
docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}} {{end}}' web
docker inspect -f '{{json .Mounts}}' web
docker inspect -f '{{.Config.User}}' web                  # empty means root
docker image inspect -f '{{.Size}}' nginx:stable-alpine   # bytes
```

Or pipe to `jq` if you have it: `docker inspect web | jq '.[0].State'`.

### Logs: where they go

Docker captures **stdout and stderr** of the main process. Anything an app writes to a file inside the container does not show up in `docker logs` (that is why the official Nginx image symlinks its log files to `/dev/stdout` and `/dev/stderr`).

By default the `json-file` log driver stores logs under `/var/lib/docker/containers/<id>/` with **no size limit**. A chatty container can fill the disk. Cap it per container:

```sh
docker run -d --log-opt max-size=10m --log-opt max-file=3 ...
```

or for every new container in `/etc/docker/daemon.json` (restart the daemon afterwards; existing containers keep their old settings until recreated):

```json
{
  "log-driver": "local",
  "log-opts": { "max-size": "10m", "max-file": "3" }
}
```

The `local` driver rotates and compresses by default.

## Restart policies

What Docker does when the main process exits, or the daemon (and host) restarts:

| Policy | Restarts on crash? | After `docker stop`? | After daemon/host restart? |
| --- | --- | --- | --- |
| `no` (default) | No | No | No |
| `on-failure[:5]` | Only if exit code is not 0, optionally at most 5 times | No | Not reliably; do not count on it |
| `always` | Yes | Not now, but it comes back when the daemon restarts | Yes |
| `unless-stopped` | Yes | No, and it stays stopped after a daemon restart | Yes, unless you stopped it |

```sh
docker run -d --restart unless-stopped --name web nginx:stable-alpine
docker update --restart on-failure:5 web          # change on an existing container
```

```yaml
services:
  web:
    restart: unless-stopped
```

`unless-stopped` is the usual choice for long-running services on a single host. Restarts back off with growing delays, so a crash loop shows up in `docker ps` as `Restarting (1) 3 seconds ago`. Look at `docker logs` to find out why; a restart policy hides crashes, it does not fix them.

## Resource limits

Without limits, one container can use all of the host's memory and CPU. Limits are enforced by cgroups.

| Flag | Compose | Effect |
| --- | --- | --- |
| `--memory 256m` | `mem_limit: 256m` or `deploy.resources.limits.memory` | Hard cap. Exceeding it gets the process killed by the kernel's OOM killer: exit code 137 and `OOMKilled: true`. |
| `--memory-reservation 128m` | `mem_reservation` | Soft limit, applied when the host is under memory pressure |
| `--cpus 1.5` | `cpus: 1.5` or `deploy.resources.limits.cpus` | At most 1.5 CPUs' worth of time. Exceeding it throttles (slows), never kills. |
| `--pids-limit 200` | `pids_limit: 200` | Max processes/threads; stops fork bombs |

```yaml
services:
  app:
    deploy:
      resources:
        limits:
          cpus: "1.0"
          memory: 256M
```

Watch actual usage with `docker stats`. Note that some runtimes (older JVMs, some Node versions) size their heaps from the **host's** memory, not the container limit, and get OOM-killed; check your runtime's container-awareness settings.

## Disk usage and cleanup

Docker never deletes anything on its own. Images, stopped containers, unused volumes and build cache pile up until the disk is full.

```sh
docker system df          # summary: images, containers, local volumes, build cache, and how much is reclaimable
docker system df -v       # per image, per container, per volume
```

### Prune commands

> **Read before running.** Prune commands delete things permanently and do not ask about individual items. `docker system prune` asks once for confirmation; adding `-f` skips that. Never run them with `-f` on a server you do not fully understand.

| Command | Deletes | Risk |
| --- | --- | --- |
| `docker container prune` | All **stopped** containers | Their writable layers are gone (anything not in a volume) |
| `docker image prune` | **Dangling** images (untagged, `<none>`) | Low |
| `docker image prune -a` | Every image not used by a container, including tagged ones | You will re-download / rebuild them |
| `docker builder prune` | Build cache | Next builds are slow once |
| `docker network prune` | Networks no container uses | Low |
| `docker volume prune` | Unused **anonymous** volumes (Engine 23.0+) | **Data loss** if something important was in one |
| `docker volume prune -a` | **All** unused volumes, including named ones | **Data loss: databases of stopped stacks are deleted** |
| `docker system prune` | Stopped containers, unused networks, dangling images, build cache | Medium |
| `docker system prune -a --volumes` | All of the above, all unused images, and unused anonymous volumes | High |

"Unused" means "no container currently references it". A database volume whose stack you ran `docker compose down` on is **unused**, and a volume prune with `-a` deletes it.

Safer, targeted cleanup for this repo:

```sh
docker images --filter reference='learn-docker/*'                  # see what you built here
docker image rm $(docker images -q --filter reference='learn-docker/*')
docker builder prune                                               # build cache only
```

## Tagging and pushing images

```sh
docker build -t learn-docker/02-app:1.0.0 .
docker tag learn-docker/02-app:1.0.0 ghcr.io/<you>/app:1.0.0      # another name for the same image ID
docker login ghcr.io                                              # stores credentials in ~/.docker/config.json
docker push ghcr.io/<you>/app:1.0.0
```

The registry is part of the image name, so `docker push` knows where to send it from the tag alone. A tag without a registry (`learn-docker/02-app`) would push to Docker Hub under the account `learn-docker`, which fails unless you own it.

Try it locally, no account needed, with Docker's own registry image:

```sh
docker run -d --name registry -p 5001:5000 registry:2
docker tag learn-docker/02-app:1.0.0 localhost:5001/app:1.0.0
docker push localhost:5001/app:1.0.0
docker image rm localhost:5001/app:1.0.0
docker pull localhost:5001/app:1.0.0
docker rm -f registry
```

(`localhost` registries are allowed over plain HTTP; any other host needs TLS or an `insecure-registries` entry in `daemon.json`.)

Tagging conventions that work:

- An immutable version tag per build: `1.4.2`, or the git commit SHA. Never overwrite it.
- Optional movable tags on top: `1.4`, `1`, `latest`.
- Deploy by version tag or digest, never by `latest`.

## Docker Compose lifecycle

All commands run from the directory containing `docker-compose.yml` (or pass `-f path/to/file`). Compose names everything `<project>-<service>-<n>`, where the project defaults to the directory name or the top-level `name:` in the file.

| Command | Does |
| --- | --- |
| `docker compose up -d` | Create networks and volumes, then create and start all services in the background. Re-running it is safe: only services whose config or image changed are **recreated**. |
| `docker compose up -d --build` | Rebuild images with a `build:` section first |
| `docker compose up -d --force-recreate app` | Recreate a service even if nothing changed (its writable layer is reset) |
| `docker compose ps` | Services of this project, with state and health. `-a` includes exited ones. |
| `docker compose logs -f app` | Follow logs of one service (omit the name for all, interleaved) |
| `docker compose exec app sh` | Shell in the running `app` container |
| `docker compose run --rm app sh` | New one-off container from the `app` service definition (works even if `app` keeps crashing) |
| `docker compose restart app` | Stop and start the **same** container. Does **not** apply changes to `docker-compose.yml`; use `up -d` for that. |
| `docker compose stop` / `start` | Stop / start without removing anything |
| `docker compose pull` | Pull newer versions of the images' tags |
| `docker compose build` | Build images without starting anything |
| `docker compose config` | Print the final config after merging files and substituting `.env` variables. `-q` only validates. Run it whenever something looks wrong. |
| `docker compose down` | Stop and **remove** containers and networks. Named volumes are **kept**. |
| `docker compose down -v` | Same, **and delete the named volumes** declared in the file. |
| `docker compose down --rmi local` | Same, and remove images Compose built (those without a custom `image:` name) |

> **`docker compose down -v` deletes your data.** Database volumes, uploads, everything in the stack's named volumes is gone, with no confirmation prompt. Use plain `down` unless you really want a clean slate.

`restart` vs `up -d` trips everyone up at least once: after editing `docker-compose.yml` or `.env`, run `docker compose up -d`. `restart` keeps the old container with the old settings.

### Health and startup order

```yaml
services:
  app:
    depends_on:
      db:
        condition: service_healthy     # wait until db's healthcheck passes
  db:
    image: postgres:16-alpine
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U postgres"]
      interval: 5s
      timeout: 3s
      retries: 5
```

Plain `depends_on: [db]` only waits for the db container to **start**, not to be ready to accept connections. Use `condition: service_healthy` with a real health check, and still make the app retry on connection errors: databases restart, too. `docker compose up -d --wait` blocks until every service is running and healthy (and fails if one is not), which is handy in scripts and CI.

Practice: [Usecase 05](../usecases/05-compose-full-stack/).

## Upgrading an image safely

1. Read the release notes of the new version (databases especially: major versions often need a data migration, and the new image will refuse to start on old data).
2. Change the tag in `docker-compose.yml`, for example `postgres:16-alpine` to a newer pinned tag.
3. `docker compose pull`, then `docker compose up -d`. Compose recreates only the changed service; named volumes stay attached.
4. Watch `docker compose logs -f` and `docker compose ps` for a few minutes.
5. Roll back by restoring the old tag and running `up -d` again (only safe if the new version did not migrate the data).
