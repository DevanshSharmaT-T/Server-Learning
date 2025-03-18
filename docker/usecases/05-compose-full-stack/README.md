# 05 — Full Stack with Compose

**Level:** 🟡 Intermediate · **Time:** ~25 min

## Goal

Run a realistic three-tier stack with one command: an Nginx reverse proxy in front of a Python app that stores a counter in Redis. Configuration comes from a `.env` file, services start only when their dependencies are **healthy**, and the data lives in a named volume that survives `docker compose down`.

## Diagram

```
                ┌──────────────────── network learn-docker-05_default ─────────────────────┐
 curl :8080 ───>│ proxy (nginx:80) ──> app (python:8000) ──> redis (6379) ──> volume       │
                │                       learn-docker/05-app   redis:7-alpine    redis-data │
                └───────────────────────────────────────────────────────────────────────────┘
 start order:     3rd                   2nd, after redis       1st
                                        is healthy
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | The three services, health checks, startup order, volume |
| `.env.example` | Template for `.env`: the Redis password and the greeting |
| `nginx.conf` | Proxies everything to `app:8000` |
| `app/app.py` | Counter app. Standard library only: talks to Redis over a raw socket. |
| `app/Dockerfile` | Builds `learn-docker/05-app`, non-root |
| `verify.sh` | Checks config, health, traffic, exposure and persistence |

## Run

```sh
cp .env.example .env
# edit .env and set a real REDIS_PASSWORD
docker compose up -d --build
```

Watch the startup order: Compose starts `redis`, waits for it to be **healthy**, starts `app`, waits for **it** to be healthy, then starts `proxy`.

```sh
docker compose ps
curl http://localhost:8080
curl http://localhost:8080
```

```
Hello from the full stack
This page has been viewed 2 times.
Served by container 4b1e0c2d9a7f
```

## Walkthrough

### Configuration from `.env`

```yaml
REDIS_PASSWORD: "${REDIS_PASSWORD:?set REDIS_PASSWORD in .env (cp .env.example .env)}"
GREETING: ${GREETING:-Hello from the full stack}
```

Compose reads `.env` in the project folder and substitutes `${...}` **in the compose file** before anything starts.

| Syntax | Meaning |
| --- | --- |
| `${VAR}` | Value of `VAR`, or empty with a warning if unset |
| `${VAR:-default}` | `default` if `VAR` is unset or empty |
| `${VAR:?message}` | Stop with `message` if `VAR` is unset or empty: required settings |

Shell environment variables win over `.env`: `GREETING="Hi" docker compose up -d` overrides the file.

`.env` holds real secrets, so it is listed in the repo's `.gitignore`. Commit `.env.example` with placeholder values instead, so others know which variables exist.

See the final, fully substituted configuration:

```sh
docker compose config
```

Run this whenever something looks wrong. Note that it prints the password in clear text: so does `docker inspect` on the redis container, because it is on the command line. Environment variables are configuration, not a vault; for stronger protection use Compose `secrets:` (mounted as files) or an external secrets manager.

### Health checks and startup order

```yaml
app:
  healthcheck:
    test: ["CMD", "python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/healthz', timeout=2)"]
  depends_on:
    redis:
      condition: service_healthy
```

| `depends_on` form | Waits until the dependency is... |
| --- | --- |
| `depends_on: [redis]` | **started** (the process launched; maybe not listening yet) |
| `condition: service_healthy` | **healthy** (its `healthcheck` passed) |
| `condition: service_completed_successfully` | **finished with exit code 0** (for one-shot jobs like migrations) |

A health check is just a command run inside the container; exit code 0 means healthy. Each image needs a check that works with the tools it contains: `redis-cli ping` for Redis, Python's `urllib` for the app (its image has no `curl`).

Startup order only helps at startup. If Redis restarts later, the app must cope: this one opens a fresh connection per request and returns a 503 with a clear message while Redis is down. Try it:

```sh
docker compose stop redis
curl -i http://localhost:8080       # 503 cannot reach Redis at redis:6379 ...
docker compose start redis
```

Inspect what the health checks saw:

```sh
docker inspect -f '{{json .State.Health}}' learn-docker-05-app-1
```

### Service names, not `localhost`

```yaml
REDIS_HOST: redis
```

All three services share the project's default network, where each service name resolves to that container. Inside the app container, `localhost` is the app container itself; Redis is at `redis`. Nginx finds the app the same way: `proxy_pass http://app:8000;`.

### Only the front door is published

Only `proxy` has `ports:`. The app and Redis are reachable from other containers on the network, never from outside. Publishing a database port "just for debugging" is a classic way to get a database on the internet. To poke at Redis, go inside:

```sh
docker compose exec redis redis-cli get hits
```

(`REDISCLI_AUTH` is set in the redis container, so `redis-cli` authenticates automatically.)

### Data in a named volume

```yaml
redis:
  command: [redis-server, --appendonly, "yes", ...]
  volumes:
    - redis-data:/data
```

Redis writes its append-only file to `/data`, which is the named volume `learn-docker-05_redis-data`. Prove it survives the containers:

```sh
curl -s http://localhost:8080 | grep viewed
docker compose down                         # containers and network removed, volume kept
docker compose up -d
curl -s http://localhost:8080 | grep viewed # counter continues
```

> **Warning:** `docker compose down -v` also deletes `redis-data`. The counter (in real life: your database) is gone, with no confirmation prompt.

### Restart policy

`restart: unless-stopped` on every service: if a process crashes, Docker starts it again, and after a host reboot the stack comes back up on its own, unless you stopped it deliberately.

## Verify

```sh
./verify.sh
```

Near the end it recreates the `redis` container (`up -d --force-recreate --wait redis`) and checks that the counter continued, which proves the data is in the volume, not in the container.

## Gotchas

- `docker compose restart` does **not** apply changes to `docker-compose.yml` or `.env`. Use `docker compose up -d`, which recreates only what changed.
- After changing `app/app.py`, add `--build`: `docker compose up -d --build`. Without it Compose reuses the old image.
- Changing `REDIS_PASSWORD` later does not re-initialize anything; this Redis setup reads it from the command line at each start, so recreate both `redis` and `app` (`up -d` does that). Real databases such as PostgreSQL only read their password variable when the data volume is **first** initialized; changing it afterwards has no effect on the existing database.
- The `redis` image declares `VOLUME /data`. Without our `redis-data` line, Docker would still create an **anonymous** volume there. Compose keeps it across `up` recreations, but after `down` and `up` the new container gets a new, empty anonymous volume: data "mysteriously" gone. Always name your data volumes.
- A failing health check shows as `dependency failed to start: container ... is unhealthy` on `up`. `docker inspect -f '{{json .State.Health}}' <container>` shows the check's output.

## Try next

- Scale the app: `docker compose up -d --scale app=3`, then `curl` a few times and watch the "Served by container" line change (Docker's DNS returns all three, and Nginx spreads requests across them; Nginx resolves the name at startup, so run `docker compose restart proxy` after scaling).
- Split the network: put `redis` on a `backend` network, `proxy` on `frontend`, and `app` on both. Confirm the proxy can no longer resolve `redis`.
- Add a resource limit to the app (`deploy.resources.limits.memory: 64M`) and watch `docker stats`.
- Swap Redis for PostgreSQL (`postgres:16-alpine`, health check `pg_isready`). The app would then need a database driver, which is where a `requirements.txt` would come in.

## Clean up

Stop and remove the stack, **including the counter volume**:

```sh
docker compose down -v
docker image rm learn-docker/05-app
rm .env
```
