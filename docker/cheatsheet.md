# Docker Cheatsheet

## Containers

| Command | What it does |
| --- | --- |
| `docker run -d --name web -p 8080:80 nginx:stable-alpine` | Run in background, named, host port 8080 to container port 80 |
| `docker run --rm -it alpine:3.20 sh` | Throw-away interactive shell, deleted on exit |
| `docker run --rm -e KEY=value image` | Set an environment variable |
| `docker run --rm -v "$PWD":/work -w /work image cmd` | Bind-mount the current folder and work in it |
| `docker run --rm --entrypoint sh -it image` | Shell in an image whose entrypoint is something else |
| `docker ps` / `docker ps -a` | Running / all containers (with exit codes) |
| `docker logs -f --tail 100 web` | Follow the last 100 log lines |
| `docker exec -it web sh` | Shell in a running container |
| `docker stop web` / `docker start web` | Graceful stop (SIGTERM, 10s, SIGKILL) / start again |
| `docker restart web` | Stop + start |
| `docker rm -f web` | Stop and remove |
| `docker inspect web` | Full JSON: state, config, mounts, networks |
| `docker inspect -f '{{.State.ExitCode}}' web` | One field |
| `docker top web` | Processes inside |
| `docker stats --no-stream` | CPU / memory snapshot of all containers |
| `docker port web` | Published ports |
| `docker diff web` | Files changed in the writable layer (lost on `rm`) |
| `docker cp web:/etc/nginx/nginx.conf .` | Copy a file out (or in, with arguments swapped) |

## Images

| Command | What it does |
| --- | --- |
| `docker build -t name:tag .` | Build from `./Dockerfile` with `.` as context |
| `docker build -f path/Dockerfile -t name .` | Different Dockerfile, same context |
| `docker build --progress=plain .` | Show every step and whether it was `CACHED` |
| `docker build --no-cache --pull .` | Rebuild everything, refresh the base image |
| `docker build --target build .` | Stop at a named stage |
| `docker build --platform linux/amd64 .` | Build for another architecture |
| `docker build --build-arg VERSION=1.2 .` | Set an `ARG` |
| `docker images` | Local images |
| `docker image history name` | Layers and their sizes |
| `docker image inspect -f '{{.Config.User}}' name` | Image metadata (user, cmd, env, size...) |
| `docker pull name:tag` / `docker push name:tag` | Download / upload |
| `docker tag src:tag registry/repo:tag` | Add another name to an image |
| `docker image rm name:tag` | Remove an image |
| `docker login registry` | Store registry credentials |

## Volumes and networks

| Command | What it does |
| --- | --- |
| `docker volume ls` / `create` / `inspect` / `rm` | Manage named volumes |
| `docker run -v data:/var/lib/app image` | Named volume |
| `docker run -v "$PWD/conf":/etc/app:ro image` | Read-only bind mount |
| `docker run --tmpfs /tmp image` | In-memory mount |
| `docker network ls` / `create` / `inspect` / `rm` | Manage networks |
| `docker network create appnet` | User-defined bridge (has DNS by container name) |
| `docker run --network appnet --name api image` | Join a network; reachable as `api` |
| `docker network connect appnet web` | Attach a running container to another network |

## Compose

| Command | What it does |
| --- | --- |
| `docker compose up -d` | Create / update and start everything in the background |
| `docker compose up -d --build` | Rebuild images first |
| `docker compose up -d --force-recreate svc` | Recreate a service even if unchanged |
| `docker compose up -d --wait` | Wait until services are running/healthy |
| `docker compose ps` / `ps -a` | Services and their state / health |
| `docker compose logs -f svc` | Follow one service's logs |
| `docker compose exec svc sh` | Shell in a running service |
| `docker compose run --rm svc sh` | One-off container from the service definition |
| `docker compose config` | Final merged config with variables substituted |
| `docker compose restart svc` | Restart the same container (ignores compose file changes) |
| `docker compose stop` / `start` | Stop / start without removing |
| `docker compose pull` | Pull newer images for the configured tags |
| `docker compose down` | Remove containers and networks; **keep volumes** |
| `docker compose down -v` | **Also delete named volumes (data loss)** |

## Cleanup

> Read [the prune table](docs/04-operations.md#prune-commands) first. Volume prunes and `-a` variants delete things you may still want.

| Command | Removes |
| --- | --- |
| `docker system df` | Nothing: shows usage and what is reclaimable |
| `docker container prune` | Stopped containers |
| `docker image prune` | Dangling (`<none>`) images |
| `docker builder prune` | Build cache |
| `docker system prune` | Stopped containers, unused networks, dangling images, build cache |
| `docker image rm $(docker images -q --filter reference='learn-docker/*')` | Everything built in this repo section |

## Snippets

### Dockerfile (interpreted language)

```dockerfile
# syntax=docker/dockerfile:1
FROM python:3.12-slim
ENV PYTHONUNBUFFERED=1
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
RUN useradd -r -u 10001 app
COPY . .
USER app
EXPOSE 8000
CMD ["python", "app.py"]
```

### Dockerfile (compiled, multi-stage)

```dockerfile
# syntax=docker/dockerfile:1
FROM golang:1.23-alpine AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -ldflags="-s -w" -o /out/app .

FROM gcr.io/distroless/static-debian12:nonroot
COPY --from=build /out/app /app
ENTRYPOINT ["/app"]
```

### Entrypoint wrapper script

```sh
#!/bin/sh
set -e
# ...setup work...
exec "$@"            # hand PID 1 to the CMD
```

```dockerfile
COPY docker-entrypoint.sh /usr/local/bin/
ENTRYPOINT ["docker-entrypoint.sh"]
CMD ["python", "app.py"]
```

### `.dockerignore`

```
.git
.env
node_modules
__pycache__/
*.log
Dockerfile
.dockerignore
```

### Compose: app + database with health check

```yaml
services:
  app:
    build: .
    image: myorg/app
    ports: ["8080:8000"]
    environment:
      DATABASE_HOST: db
      DATABASE_PASSWORD: ${DB_PASSWORD:?set in .env}
    depends_on:
      db:
        condition: service_healthy
    restart: unless-stopped

  db:
    image: postgres:16-alpine
    environment:
      POSTGRES_PASSWORD: ${DB_PASSWORD:?set in .env}
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U postgres"]
      interval: 5s
      timeout: 3s
      retries: 5
    volumes:
      - pgdata:/var/lib/postgresql/data
    restart: unless-stopped

volumes:
  pgdata:
```

### Compose: limits, logs, init

```yaml
services:
  app:
    init: true                         # tiny init as PID 1: forwards signals, reaps zombies
    deploy:
      resources:
        limits: { cpus: "1.0", memory: 256M }
    logging:
      driver: json-file
      options: { max-size: "10m", max-file: "3" }
```

### Reach the host from a container

```yaml
services:
  app:
    extra_hosts:
      - "host.docker.internal:host-gateway"   # needed on Linux; built in on Docker Desktop
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Main process finished (nothing kept running in the foreground?) |
| `1` | Application error: read the logs |
| `125` | `docker run` itself failed |
| `126` | Command not executable (permissions) |
| `127` | Command not found |
| `137` | SIGKILL: out of memory or stop timeout |
| `143` | SIGTERM: normal `docker stop` |

## Inspect templates

| Template | Shows |
| --- | --- |
| `{{.State.Status}}` | `running`, `exited`, `restarting`... |
| `{{.State.ExitCode}}` / `{{.State.OOMKilled}}` | Why it stopped |
| `{{.State.Health.Status}}` | `starting`, `healthy`, `unhealthy` |
| `{{json .State.Health}}` | Health check history with output |
| `{{.RestartCount}}` | How often the restart policy kicked in |
| `{{json .Mounts}}` | Volumes and bind mounts |
| `{{range .NetworkSettings.Networks}}{{.IPAddress}} {{end}}` | IP per network |
| `{{json .Config.Env}}` | Environment variables |
| `{{.Config.User}}` | User (empty = root) |
| `{{.HostConfig.RestartPolicy.Name}}` | Restart policy |
