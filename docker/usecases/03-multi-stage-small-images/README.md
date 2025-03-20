# 03 — Multi-Stage Builds, Small Images

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Goal

Build a Go web service with the full Go toolchain, but ship only the compiled binary in an empty (`scratch`) image that runs as a non-root user. Compare it with a single-stage build of the same code.

## Diagram

```
 Stage "build"  FROM golang:1.23-alpine            Final stage  FROM scratch
 ┌────────────────────────────────────┐            ┌───────────────────────────┐
 │ Go compiler, stdlib, Alpine, sh    │            │ /server   (one file)      │
 │ /src/main.go, /src/go.mod          │──COPY ───> │ USER 65532:65532          │
 │ /out/server  (static binary)       │  --from    │ ENTRYPOINT ["/server"]    │
 └────────────────────────────────────┘  =build    └───────────────────────────┘
        thrown away after the build                    learn-docker/03-app:multi
```

## Files

| File | Purpose |
| --- | --- |
| `main.go`, `go.mod` | The app: `/`, `/whoami` (prints its UID), `/healthz`. Standard library only. |
| `Dockerfile` | Two stages: build with `golang`, run on `scratch` |
| `Dockerfile.single` | The same app in one stage, for comparison |
| `.dockerignore` | Keeps docs and scripts out of the build context |
| `docker-compose.yml` | Builds the multi-stage image and runs it on port 8080 |
| `verify.sh` | Checks it works, runs as non-root, and is small |

## Run

```sh
docker compose up -d --build
curl http://localhost:8080
curl http://localhost:8080/whoami
```

```
Hello from a multi-stage Go image
uid=65532 gid=65532
```

Now build the single-stage version and compare sizes:

```sh
docker build -f Dockerfile.single -t learn-docker/03-app:single .
docker images learn-docker/03-app
```

```
REPOSITORY            TAG       IMAGE ID       CREATED          SIZE
learn-docker/03-app   single    ...            ...              ~300MB
learn-docker/03-app   multi     ...            ...              ~6MB
```

Exact numbers vary with Go and Alpine versions (and Docker Desktop's newer image store may report sizes differently), but expect a difference of roughly 50x. Same code, same behavior.

## Walkthrough

### Two `FROM` lines, two stages

```dockerfile
FROM golang:1.23-alpine AS build
...
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/server .

FROM scratch
COPY --from=build /out/server /server
```

Each `FROM` starts a fresh stage with its own filesystem. `AS build` names the first one so later stages can refer to it. Only the **last** stage becomes the tagged image; everything in `build` (compiler, sources, module cache) is discarded. `COPY --from=build` is the only bridge between them.

### Why `CGO_ENABLED=0`?

`scratch` contains nothing, not even the C library (`libc`) that most Linux programs load at startup. With cgo disabled, Go produces a **static** binary that needs no libc, so it runs on an empty filesystem. If you build with cgo and copy the binary into `scratch`, the container fails to start with a confusing "no such file or directory" error about the binary, even though it is there: the missing file is the dynamic loader.

### `scratch` vs `alpine` vs distroless for the final stage

| Final stage | Size added | Shell for debugging | CA certificates / time zones | Notes |
| --- | --- | --- | --- | --- |
| `scratch` | 0 | No | No (copy them in if needed) | What this usecase uses |
| `gcr.io/distroless/static-debian12:nonroot` | ~2 MB | No | Yes | Has a `nonroot` user, `/etc/passwd`, CA certs. Good default for Go. |
| `alpine:3.20` | ~8 MB | Yes (`sh`) | Installable with `apk` | Easiest to debug, slightly larger attack surface |

This app makes no outgoing HTTPS calls, so `scratch` is enough. An app that calls HTTPS APIs needs CA certificates: `COPY --from=build /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/` or a distroless base.

### Non-root with a numeric user

```dockerfile
USER 65532:65532
```

`scratch` has no `/etc/passwd`, so names like `app` cannot be resolved and `USER app` would fail at start. Numbers always work. `/whoami` proves the process is not root:

```sh
curl http://localhost:8080/whoami                                  # uid=65532 gid=65532
docker image inspect -f '{{.Config.User}}' learn-docker/03-app:multi   # 65532:65532
```

Compare the single-stage image: it has no `USER`, so it runs as root.

```sh
docker run --rm -d --name learn-docker-03-single -p 8081:8080 learn-docker/03-app:single
curl http://localhost:8081/whoami                                  # uid=0 gid=0
docker rm -f learn-docker-03-single
```

### A health check without curl

```dockerfile
HEALTHCHECK ... CMD ["/server", "-healthcheck"]
```

There is no `curl`, `wget` or even `sh` in `scratch`, so the health check calls the binary itself with a flag that makes it request `/healthz` and exit 0 or 1 (see `probe()` in `main.go`). Note the exec form: the shell form would need `/bin/sh`, which does not exist here.

```sh
docker compose ps        # STATUS shows (healthy) after ~10s
```

### What is (not) inside

```sh
docker image history learn-docker/03-app:multi       # one real layer: the binary
docker compose exec app sh                           # fails: there is no shell
docker run --rm learn-docker/03-app:single ls /usr/local/go/bin    # the whole toolchain ships in "single"
```

Debugging a shell-less container: use `docker compose logs`, `docker inspect`, or attach a debug container that shares its namespaces, for example:

```sh
docker run --rm -it --pid container:learn-docker-03-app-1 --network container:learn-docker-03-app-1 alpine:3.20 sh
# inside: ps (you see /server), wget -qO- http://127.0.0.1:8080/healthz
```

## Verify

```sh
./verify.sh
```

It checks that the app answers, runs as a non-zero UID, has `USER` set in the image, is healthy, contains no shell, and that the final image is under 20 MB.

## Gotchas

- Only the last stage is tagged. If you add a test stage after the runtime stage, your "image" becomes the test stage. Keep the runtime stage last, or build with `--target`.
- `COPY --from=build` paths are paths in the **build stage's** filesystem, not your host.
- `scratch` has no CA certificates and no time zone data. HTTPS calls fail with certificate errors and `time.LoadLocation("Europe/Berlin")` fails, unless you copy those files in or embed them (Go: `import _ "time/tzdata"`).
- No shell means no `docker exec ... sh`. That is a security win, and the reason the debug-container trick above exists.
- Docker Desktop with the containerd image store may report image sizes differently from the classic store (for example, counting compressed and uncompressed content). The ratio between the two images is what matters.

## Try next

- Change the final stage to `FROM gcr.io/distroless/static-debian12:nonroot`, replace `USER 65532:65532` with `USER nonroot`, rebuild with `docker compose up -d --build`, and compare sizes.
- Build only the first stage: `docker build --target build -t learn-docker/03-app:build .` and look at its size.
- Cross-compile for ARM without emulation: add `ARG TARGETARCH` in the build stage, use `GOARCH=$TARGETARCH` in the `go build` line, put `--platform=$BUILDPLATFORM` on the first `FROM`, then `docker buildx build --platform linux/arm64 .`.
- Time a graceful stop: `time docker compose stop app`. The app handles `SIGTERM`, so it is fast.

## Clean up

```sh
docker compose down
docker rm -f learn-docker-03-single 2>/dev/null
docker image rm learn-docker/03-app:multi learn-docker/03-app:single learn-docker/03-app:build 2>/dev/null
```
