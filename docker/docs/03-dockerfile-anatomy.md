# Dockerfile Anatomy

## A minimal complete Dockerfile

This is close to the one in [Usecase 02](../usecases/02-build-an-image/). Every instruction is explained below.

```dockerfile
# syntax=docker/dockerfile:1

# Base image: an OS userland plus Python. Pin the tag.
FROM python:3.12-alpine

# Settings for the app and for Python itself. Kept in the image.
ENV PYTHONUNBUFFERED=1 \
    PORT=8000

# All following relative paths are under /app (created if missing).
WORKDIR /app

# Dependencies first: they change rarely, so this layer stays cached.
COPY packages.txt .
RUN xargs apk add --no-cache < packages.txt

# An unprivileged user to run as.
RUN adduser -D -H -u 10001 app

# Code last: it changes on every commit.
COPY . .

USER app
EXPOSE 8000
HEALTHCHECK --interval=10s --timeout=3s CMD curl -fsS http://127.0.0.1:8000/healthz || exit 1
CMD ["python", "app.py"]
```

Build and run:

```sh
docker build -t learn-docker/02-app .      # "." is the build context
docker run --rm -p 8080:8000 learn-docker/02-app
```

## How a build works

1. The CLI sends the **build context** (the directory you pass, usually `.`, minus anything in `.dockerignore`) to the builder.
2. The builder executes the instructions top to bottom. `RUN`, `COPY` and `ADD` each produce a filesystem layer; the rest only change image metadata.
3. Before running a step, the builder checks its cache. If the instruction, its inputs, and every step before it are unchanged, it reuses the cached layer and prints `CACHED`.
4. The result is tagged with the name from `-t`.

`COPY` and `ADD` can only see files inside the build context. `COPY ../shared .` does not work; move the context up a directory instead (`docker build -f app/Dockerfile .`).

## Instructions

### `FROM`

```dockerfile
FROM python:3.12-alpine
FROM golang:1.23-alpine AS build     # name a stage for multi-stage builds
FROM scratch                         # empty image: nothing at all, not even a shell
```

Starts a new build stage from a base image. Choosing it is the biggest decision in the file:

| Base | Size | Has a shell and package manager? | Good for |
| --- | --- | --- | --- |
| `debian:bookworm-slim`, `python:3.12-slim` | Medium | Yes (`apt`) | Most apps; glibc, best compatibility |
| `alpine:3.20`, `python:3.12-alpine` | Small | Yes (`apk`), BusyBox tools | Small images; uses musl libc, which occasionally breaks prebuilt binaries |
| `gcr.io/distroless/static-debian12` | Tiny | No | Static binaries in production |
| `scratch` | Zero | No | Fully static binaries (Go with `CGO_ENABLED=0`, Rust with musl) |

Always pin a tag. `FROM python` (implicitly `:latest`) can change under you between two builds.

### `RUN`

```dockerfile
RUN apk add --no-cache curl
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates \
 && rm -rf /var/lib/apt/lists/*
```

Runs a command **at build time** and saves the filesystem changes as a layer. Chain related commands with `&&` in one `RUN` so cleanup happens in the same layer as the mess (files deleted in a later layer still ship in the earlier one). `--no-cache` for `apk` and deleting `/var/lib/apt/lists/*` for `apt` keep package indexes out of the image.

Run `apt-get update` in the **same** `RUN` as `apt-get install`. On separate lines the cached `update` layer gets old and later installs fail or install stale versions.

### `COPY` vs `ADD`

```dockerfile
COPY requirements.txt .
COPY --chown=app:app src/ ./src/
COPY --from=build /out/server /server     # from another stage (multi-stage)
```

`COPY` copies files from the build context (or another stage) into the image. That is all it does, which is why you should prefer it.

`ADD` does the same plus two surprises: it can download a URL, and it **automatically extracts** local tar archives. Use `ADD` only when you want exactly that extraction; otherwise use `COPY`, so a `.tar.gz` you meant to copy is not silently unpacked.

Trailing slashes matter: `COPY a.txt b.txt /dest/` needs the `/` when copying several files.

### `WORKDIR`

```dockerfile
WORKDIR /app
```

Sets the working directory for every following `RUN`, `COPY`, `CMD` and `ENTRYPOINT`, and for `docker exec`. Creates it if it does not exist. Use it instead of `RUN cd /app && ...` (a `cd` only lasts for that one `RUN`).

### `ENV` and `ARG`

```dockerfile
ARG APP_VERSION=dev                 # build-time only: docker build --build-arg APP_VERSION=1.2.0
ENV APP_VERSION=${APP_VERSION}      # copy it into the runtime environment if the app needs it
ENV PYTHONUNBUFFERED=1
```

| | `ARG` | `ENV` |
| --- | --- | --- |
| Available during build | Yes (after its declaration) | Yes |
| Available in running container | No | Yes |
| Set from outside | `--build-arg NAME=value` | `docker run -e NAME=value` (overrides the image value) |
| Saved in the image | Visible in `docker image history` | Visible in `docker image inspect` |

**Neither is for secrets.** Both are readable by anyone who has the image. Pass runtime secrets with `-e`/`env_file` at run time (or a secrets manager), and build-time secrets with BuildKit secret mounts:

```dockerfile
RUN --mount=type=secret,id=npmrc,target=/root/.npmrc npm ci
```

```sh
docker build --secret id=npmrc,src=$HOME/.npmrc .
```

An `ARG` declared **before** `FROM` can be used in the `FROM` line only (`ARG BASE=alpine:3.20` then `FROM ${BASE}`). Declare it again after `FROM` to use it in the stage.

### `EXPOSE`

```dockerfile
EXPOSE 8000
```

**Documentation only.** It records "this app listens on 8000" in the image metadata. It does **not** publish the port, open a firewall, or make the app listen anywhere. You still need `-p 8080:8000` (or `ports:` in Compose) to reach it from the host. The one thing it does affect is `docker run -P` (capital P), which publishes every exposed port to a random host port.

### `USER`

```dockerfile
RUN adduser -D -H -u 10001 app      # Alpine/BusyBox; on Debian: useradd -r -u 10001 app
USER app
# in scratch/distroless there is no /etc/passwd to add to, so use numbers:
USER 65532:65532
```

Every following `RUN`, plus `CMD`/`ENTRYPOINT` at runtime, runs as this user. Without `USER`, your app runs as **root inside the container**. Root in a container is still constrained by namespaces and dropped capabilities, but any container escape or bind-mount mistake then happens with root privileges. Run as non-root unless the app truly needs root.

Things to know:

- Files `COPY`'d in are owned by root unless you use `COPY --chown=app:app`. A non-root app can read them (fine) but not write them (usually also fine: code should not be writable).
- A non-root user cannot bind ports below 1024 by default. Listen on 8000 or 8080 inside the container and publish it however you like.
- Directories the app writes to must belong to that user. For a named volume, create the directory in the image with the right owner; Docker copies that ownership into a new, empty volume on first mount.

### `CMD` vs `ENTRYPOINT`

Both define what runs when the container starts. The difference is how they combine with arguments you pass to `docker run`.

| Dockerfile | `docker run img` runs | `docker run img --debug` runs |
| --- | --- | --- |
| `CMD ["python", "app.py"]` | `python app.py` | `--debug` (replaces CMD entirely) |
| `ENTRYPOINT ["python", "app.py"]` | `python app.py` | `python app.py --debug` |
| `ENTRYPOINT ["python", "app.py"]` + `CMD ["--port", "8000"]` | `python app.py --port 8000` | `python app.py --debug` (CMD = default arguments) |

Rule of thumb: use `CMD` alone for normal apps, so `docker run img sh` gives you a shell to debug with. Use `ENTRYPOINT` when the image is a single tool (`docker run my-cli --help`), or for a wrapper script that does setup and then runs `"$@"`. Override an entrypoint with `docker run --entrypoint sh img`.

#### Exec form vs shell form

```dockerfile
CMD ["python", "app.py"]     # exec form (JSON array): runs python directly as PID 1
CMD python app.py            # shell form: runs /bin/sh -c "python app.py"
```

Prefer the **exec form**. With the shell form, the shell is the container's main process, and depending on the shell it may stay running as PID 1 with your app as its child. A shell does not forward `SIGTERM` to its children, so `docker stop` waits 10 seconds, then `SIGKILL`s everything: your app never gets a chance to finish requests or flush data, and the container exits with code 137 instead of 0 or 143.

The exec form needs double quotes (it is JSON). `CMD ['python', 'app.py']` is not valid JSON, so Docker silently treats it as shell form.

#### PID 1 and signals

The process that runs as PID 1 inside the container has two extra jobs:

1. **Handle signals.** The kernel does not apply default actions (like "terminate on `SIGTERM`") to PID 1. If your app does not install a `SIGTERM` handler, `docker stop` has no effect until the 10-second timeout and `SIGKILL`. Many runtimes (Go, Node, the JVM) handle it or exit anyway; plain Python scripts often do not. Usecase 02's app installs a handler.
2. **Reap zombies.** If your app spawns child processes, PID 1 must collect them when they exit.

If your app does neither well, let Docker insert a tiny init process in front of it:

```sh
docker run --init ...          # or in Compose: init: true
```

#### Wrapper scripts must `exec`

A common pattern is an entrypoint script that prepares something, then starts the app. The last line must replace the shell with the app, so the app becomes PID 1:

```sh
#!/bin/sh
set -e
echo "running migrations..."
exec python app.py             # without exec: sh stays PID 1, the app never sees SIGTERM
```

Never end with `python app.py &`: the script exits immediately, PID 1 is gone, and the container stops with exit code 0 (practice: [Lab 01](../labs/01-container-exits-immediately/)).

### `HEALTHCHECK`

```dockerfile
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
  CMD curl -fsS http://127.0.0.1:8000/healthz || exit 1
```

Docker runs the command inside the container on a schedule. Exit code `0` means healthy, `1` means unhealthy. After `--retries` failures in a row the container is marked `unhealthy` (shown in `docker ps`). Defaults: interval 30s, timeout 30s, start period 0s, retries 3.

- It only **reports**. Plain Docker does not restart an unhealthy container. Compose uses it for `depends_on: condition: service_healthy`, and orchestrators and load balancers act on it.
- The command runs inside the image, so the tool must exist there. `curl` is missing from many slim images; `wget -q --spider` exists in BusyBox images, and for `scratch` images give the binary its own check mode (Usecase 03 does this).
- Compose can define or override it per service with a `healthcheck:` block.

### `LABEL`, `VOLUME`, `STOPSIGNAL`, `SHELL`

| Instruction | Use |
| --- | --- |
| `LABEL org.opencontainers.image.source="https://github.com/..."` | Metadata. The `org.opencontainers.image.*` keys are a standard. |
| `VOLUME /data` | Marks a path as a volume; if nothing is mounted there at run time, Docker creates an **anonymous** volume. Easy to end up with orphaned volumes. Prefer declaring volumes in Compose. |
| `STOPSIGNAL SIGQUIT` | Signal `docker stop` sends instead of `SIGTERM` (Nginx uses `SIGQUIT` for graceful shutdown). |
| `SHELL ["/bin/bash", "-o", "pipefail", "-c"]` | Shell used by shell-form `RUN`. `pipefail` makes `curl ... \| tar` fail when `curl` fails. |

## Layer caching and instruction order

The builder walks the Dockerfile top to bottom. For each step it asks "have I run exactly this before, on exactly this parent layer?" For `COPY`/`ADD` "exactly this" includes a checksum of the files copied. **The first step that misses the cache, and every step after it, runs again.**

So order instructions from **least** to **most** frequently changed:

```dockerfile
# Slow: any code change re-runs the dependency install
COPY . .
RUN pip install -r requirements.txt

# Fast: code changes only re-run the last COPY
COPY requirements.txt .
RUN pip install -r requirements.txt
COPY . .
```

The same pattern for other ecosystems: `package.json` + `package-lock.json` then `npm ci`; `go.mod` + `go.sum` then `go mod download`; `Cargo.toml` + `Cargo.lock` then a dependency build.

Things that do **not** invalidate the cache, surprisingly: the clock, or a remote change. `RUN apt-get update` stays cached for months if the line does not change. Force a full rebuild with `docker build --no-cache`, or a fresh base image with `--pull`.

See exactly what was cached:

```sh
docker build --progress=plain -t myimage .
```

Cached steps show a line `#N CACHED`. Practice: [Usecase 02](../usecases/02-build-an-image/), [Lab 04](../labs/04-slow-builds/).

## `.dockerignore`

A file next to the Dockerfile listing paths to leave out of the build context, with the same idea as `.gitignore`:

```
.git
node_modules
__pycache__/
*.log
.env
Dockerfile
README.md
```

Why it matters:

- **Speed.** The whole context is transferred to the builder before the first step runs. A forgotten `node_modules/`, dataset, or `.git` directory can be hundreds of megabytes on every build.
- **Cache.** With `COPY . .`, any change to any file in the context (including a log file or `.git`) invalidates that layer and everything after it.
- **Secrets and size.** Without it, `COPY . .` puts `.env`, SSH keys, local databases, and test data straight into your image, where anyone who pulls it can read them.

Listing `Dockerfile` and `.dockerignore` is fine: the builder still receives them, they just are not copied into the image.

## Multi-stage builds

Use one stage with the full toolchain to build, and a second, minimal stage that receives only the result:

```dockerfile
FROM golang:1.23-alpine AS build
WORKDIR /src
COPY go.mod ./
COPY *.go ./
RUN CGO_ENABLED=0 go build -o /out/server .

FROM scratch
COPY --from=build /out/server /server
USER 65532:65532
ENTRYPOINT ["/server"]
```

Only the **last** stage ends up in the tagged image. The compiler, source code and caches stay in the `build` stage and are never shipped. A Go service goes from hundreds of megabytes to a few megabytes, with a much smaller attack surface: no shell, no package manager, nothing to exploit except your binary.

Useful extras:

- `docker build --target build .` stops at a named stage (handy for a test or dev image).
- Stages that the final stage does not depend on are skipped by BuildKit, and independent stages run in parallel.
- `COPY --from=nginx:stable-alpine /etc/nginx/nginx.conf .` copies from any image, not just a stage.

Practice: [Usecase 03](../usecases/03-multi-stage-small-images/).

## Checklist for a good Dockerfile

- [ ] Pinned base image tag
- [ ] Dependency manifest copied and installed **before** the source code
- [ ] `.dockerignore` excludes `.git`, dependency folders, secrets, test data
- [ ] Package manager caches removed in the same `RUN`
- [ ] Runs as a non-root `USER`
- [ ] `CMD`/`ENTRYPOINT` in exec form; wrapper scripts end with `exec`
- [ ] App logs to stdout/stderr, not files
- [ ] Multi-stage build if there is a compile step
- [ ] No secrets in `ENV`, `ARG`, or copied files
