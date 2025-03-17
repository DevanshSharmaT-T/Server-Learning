# 02 — Build an Image

**Level:** 🟢 Beginner · **Time:** ~20 min

## Goal

Package a small Python web app as your own image with a `Dockerfile`, keep junk out of it with `.dockerignore`, see the layer cache save you time, and run it as a non-root container with a health check.

## Diagram

```
 ./ (build context)                     image learn-docker/02-app          container learn-docker-02
 ├─ Dockerfile     ──docker build──>   ┌──────────────────────────┐       ┌──────────────────────┐
 ├─ app.py                             │ COPY . .        (app.py) │       │ python app.py  :8000 │
 ├─ packages.txt                       │ RUN adduser app          │─run─> │ user: app (10001)    │ <── curl :8080
 ├─ .dockerignore                      │ RUN apk add curl         │       └──────────────────────┘
 └─ README.md, verify.sh (ignored)     │ python:3.12-alpine       │
                                       └──────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `app.py` | The app: a standard-library-only HTTP server on port 8000 |
| `packages.txt` | OS packages to install (just `curl`, for the health check). Plays the role `requirements.txt` plays in most Python projects. |
| `Dockerfile` | Build recipe, commented line by line |
| `.dockerignore` | What is **not** sent to the builder or copied into the image |
| `verify.sh` | Checks it works |

## Run

Build the image. `-t` names it; the final `.` is the **build context**, the folder whose files `COPY` can see:

```sh
docker build -t learn-docker/02-app .
docker images learn-docker/02-app
```

Run it:

```sh
docker run -d --name learn-docker-02 -p 8080:8000 learn-docker/02-app
curl http://localhost:8080
```

```
Hello from learn-docker/02-app
hostname: 3f2a9c1b7d4e
user id: 10001
```

Watch the health status change from `starting` to `healthy` after about 10 seconds:

```sh
docker ps --filter name=learn-docker-02
```

## Walkthrough

Open the `Dockerfile` alongside this section; every line has a comment. The key decisions:

### Base image

```dockerfile
FROM python:3.12-alpine
```

A pinned tag, so the build does not change when Python 3.13 becomes `latest`. Alpine keeps the image small; `python:3.12-slim` (Debian) is the more compatible choice when you depend on packages with prebuilt C extensions.

### Dependencies before code

```dockerfile
COPY packages.txt .
RUN xargs apk add --no-cache < packages.txt
RUN adduser -D -H -u 10001 app
COPY . .
```

This order is the most important habit in Dockerfile writing. Docker caches each step and reuses it as long as the step and everything above it are unchanged. Dependencies change rarely and are slow to install; code changes constantly and is quick to copy. So: dependency list first, install, **then** the code. See it in action below.

### Non-root user, exec-form CMD, health check

```dockerfile
USER app
HEALTHCHECK ... CMD curl -fsS http://127.0.0.1:8000/healthz || exit 1
CMD ["python", "app.py"]
```

- `USER app` makes the app run as UID 10001, not root. The `/` response prints `user id: 10001` to prove it.
- The JSON-array (exec) form of `CMD` makes `python` PID 1, so `docker stop` delivers `SIGTERM` straight to it. `app.py` handles `SIGTERM` and exits at once. Time it: `time docker stop learn-docker-02` takes well under a second, not 10.
- The health check runs `curl` inside the container. That is why `curl` is in `packages.txt`: the base image does not have it.

### `.dockerignore`

`COPY . .` copies the whole build context. `.dockerignore` removes `README.md`, `verify.sh`, `.git`, caches and any `.env` from it before the build even starts. Check what actually landed in the image:

```sh
docker run --rm learn-docker/02-app ls -la /app
```

Only `app.py` and `packages.txt` are there. (Passing `ls -la /app` after the image name replaces the image's `CMD` for this one run.)

## The layer cache in action

`--progress=plain` prints every step and whether it came from the cache. Run each experiment and look at the `CACHED` lines.

**1. Nothing changed.** Every step is reused, the build takes about a second:

```sh
docker build --progress=plain -t learn-docker/02-app .
```

Abridged output (step numbers after `#` will differ on your machine):

```
#7 [3/6] COPY packages.txt .
#7 CACHED
#8 [4/6] RUN xargs apk add --no-cache < packages.txt
#8 CACHED
#9 [5/6] RUN adduser -D -H -u 10001 app
#9 CACHED
#10 [6/6] COPY . .
#10 CACHED
```

**2. Change an ignored file.** Edit `README.md` (add a line anywhere) and build again: still all `CACHED`, because `README.md` is not part of the context.

**3. Change the code.** Change the default greeting in `app.py`, for example `"Hello from learn-docker/02-app"` to `"Hello again"`, and build:

```sh
docker build --progress=plain -t learn-docker/02-app .
```

The `apk add` step is still `CACHED`; only `COPY . .` runs again. This is the fast path you want for every code change.

**4. Change a dependency.** Add a line `jq` to `packages.txt` and build. Now `COPY packages.txt` changes, so the `apk add` step **and every step after it** run again. Remove the `jq` line afterwards (and build once more, from cache).

Now imagine the Dockerfile had `COPY . .` **before** the install: every code change would re-run the install. That is [Lab 04](../../labs/04-slow-builds/).

To see the new code running, replace the container:

```sh
docker rm -f learn-docker-02
docker run -d --name learn-docker-02 -p 8080:8000 learn-docker/02-app
curl http://localhost:8080
```

A running container never changes its image. A new build only takes effect in new containers.

## Verify

Rebuild and start the container as shown in [Run](#run) if you changed anything, then:

```sh
./verify.sh
```

## Gotchas

- `docker build` without a tag (`-t`) still works but leaves an image named `<none>`. Always tag.
- The image is a snapshot. Editing `app.py` does nothing to a running container: rebuild, then recreate the container.
- `EXPOSE 8000` does not publish anything. Remove `-p 8080:8000` and `curl` fails, even though the image "exposes" 8000.
- Python buffers stdout when it is not a terminal. Without `PYTHONUNBUFFERED=1`, `docker logs` can look empty for a long time.
- `COPY . .` with a missing or incomplete `.dockerignore` copies everything, including secrets in `.env` files. Anyone with the image can read them.
- Override any `ENV` at run time: `docker run -e GREETING="Hi there" ...` changes the greeting without a rebuild.

## Try next

- Run with a different greeting: `docker run --rm -p 8081:8000 -e GREETING="Configured at run time" learn-docker/02-app`, then `curl localhost:8081`.
- Comment out the `signal.signal(...)` line in `app.py`, rebuild, recreate, and `time docker stop learn-docker-02`. It takes 10 seconds and `docker ps -a` shows exit code 137.
- Switch `CMD` to shell form (`CMD python app.py`), rebuild, and look at `docker exec learn-docker-02 ps`: is `python` still PID 1? Depending on the shell, it may be `sh`.
- Look at the layers and their sizes: `docker image history learn-docker/02-app`.

## Clean up

```sh
docker rm -f learn-docker-02
docker image rm learn-docker/02-app
```

If you edited `app.py` or `packages.txt`, change them back (or `git checkout -- .` in this folder).
