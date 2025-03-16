# Core Concepts

## The big picture

```
  Dockerfile ──docker build──> image ──docker run──> container (a running process)
                                 │  ▲
                     docker push │  │ docker pull
                                 ▼  │
                              registry (Docker Hub, GHCR, your own)
```

Three nouns cover almost everything: **image** (the template), **container** (a running instance of it), **registry** (where images are stored and shared). Add **volumes** (data that outlives containers) and **networks** (how containers find each other) and you have the whole model.

## Image vs container

| | Image | Container |
| --- | --- | --- |
| What it is | A read-only stack of filesystem layers plus metadata (default command, env vars, exposed ports, user) | A process started from an image, with a thin writable layer on top |
| Created by | `docker build` or `docker pull` | `docker run` or `docker create` |
| Changes? | Never. A "changed" image is a new image with a new ID. | Yes: files written inside go into its writable layer |
| Listed by | `docker images` | `docker ps` (running), `docker ps -a` (all) |
| Analogy | A class, or a program on disk | An object, or a running program |

One image can back any number of containers at the same time. They share the image's layers on disk and each gets its own writable layer.

**The writable layer dies with the container.** `docker rm` deletes it, and so does recreating a container with `docker compose up` after a config change. Anything you need to keep must go in a **volume** or a **bind mount**. This single fact causes more lost data than any other Docker mistake (practice: [Lab 02](../labs/02-data-lost-on-recreate/)).

## Layers and the union filesystem

An image is not one big file. Each filesystem-changing instruction in a `Dockerfile` (`RUN`, `COPY`, `ADD`) produces a **layer**: a tarball of just the files that step added, changed, or deleted.

```
 ┌────────────────────────────┐
 │ writable container layer   │  <- your container's changes (lost on docker rm)
 ├────────────────────────────┤
 │ COPY app.py .              │  layer 4  (a few KB)
 │ RUN apk add curl           │  layer 3  (a few MB)
 │ WORKDIR /app               │  layer 2  (an empty dir)
 │ python:3.12-alpine         │  layers 1..n (the base image)
 └────────────────────────────┘
        read-only image layers
```

At run time a **union filesystem** (the `overlay2` storage driver on most Linux hosts) stacks these directories and shows the container a single merged view. Reading a file finds the topmost layer that has it. Writing a file that lives in a lower layer first copies it up into the writable layer ("copy-on-write"), so the image itself is never modified. Deleting a file only records a "whiteout" marker in the upper layer: the bytes are still in the lower layer.

Consequences you will meet in practice:

- **Layers are shared.** Ten images built `FROM python:3.12-alpine` store that base once.
- **Deleting in a later layer does not shrink the image.** `RUN rm big.tar` after `COPY big.tar .` still ships `big.tar` in the earlier layer. Clean up in the same `RUN` that created the mess, or use a [multi-stage build](03-dockerfile-anatomy.md#multi-stage-builds).
- **Layers are cached.** If an instruction and everything before it is unchanged, `docker build` reuses the existing layer instead of running the step again. Instruction order decides how much is reused (see [Dockerfile anatomy](03-dockerfile-anatomy.md#layer-caching-and-instruction-order)).

See the layers of any image:

```sh
docker image history nginx:stable-alpine
```

## Registries, repositories, tags, digests

A full image reference has up to four parts:

```
 registry.example.com:5000 / team/app : 1.4.2 @sha256:3f1c...
 └──────── registry ──────┘ └─ repo ─┘ └ tag ┘ └── digest ──┘
```

| Part | Default when omitted | Notes |
| --- | --- | --- |
| Registry | `docker.io` (Docker Hub) | `ghcr.io`, `quay.io`, a cloud registry, or your own |
| Repository | (required) | Official Hub images live under `library/`: `nginx` is really `docker.io/library/nginx` |
| Tag | `latest` | A **movable label**. Whoever publishes the image can point it at a new build at any time. |
| Digest | (none) | `sha256:` hash of the image manifest. **Immutable**: the same digest always means the same bytes. |

```sh
docker pull nginx:stable-alpine                    # by tag
docker images --digests nginx                      # show the digest you got
docker pull nginx@sha256:<digest>                  # by digest: exactly that build, forever
```

**`latest` is not "newest"**. It is just the tag used when you do not give one. Pin a specific tag (`postgres:16-alpine`, `nginx:1.27-alpine`) in anything you want to reproduce, and pin a digest where you need byte-for-byte certainty (production deploys, supply-chain-sensitive builds).

**Multi-architecture images.** One tag can point to a "manifest list" (also called an image index) with variants for `linux/amd64`, `linux/arm64`, and others. `docker pull` picks the one matching your machine. If an image has no variant for your architecture, you get the wrong one or none ("exec format error", see [troubleshooting](05-troubleshooting.md#exec-format-error)).

## What a container really is

A container is **not a virtual machine**. There is no guest kernel and no hardware emulation. It is a normal process on the host, started with a few kernel features switched on:

| Kernel feature | What it isolates or limits | You notice it as |
| --- | --- | --- |
| **PID namespace** | Process IDs | Your app is PID 1 and sees no host processes |
| **Mount namespace** | Filesystem view | `/` is the image, not the host's root |
| **Network namespace** | Interfaces, IPs, ports, routing | The container has its own `eth0` and its own `localhost` |
| **UTS namespace** | Hostname | `hostname` prints the container ID or the name you set |
| **IPC namespace** | Shared memory, semaphores | Containers cannot touch each other's shared memory |
| **User namespace** (optional) | UID mapping | Root in the container can be an unprivileged UID on the host (rootless mode, `userns-remap`) |
| **cgroups** | CPU, memory, PIDs, I/O **limits** and accounting | `--memory`, `--cpus`, `docker stats` |
| **Capabilities, seccomp, AppArmor/SELinux** | Which privileged operations are allowed | Some syscalls fail inside a container even as root |

Namespaces decide what a process can **see**. cgroups decide how much it can **use**.

See it for yourself:

```sh
docker run -d --name demo nginx:stable-alpine
docker exec demo ps                 # inside: nginx master is PID 1
docker top demo                     # the same processes, listed by the daemon
ps -ef | grep 'nginx: master'       # on a Linux host: same process, ordinary host PID
docker rm -f demo
```

(On Docker Desktop the last `ps` shows nothing, because the process lives inside the Desktop VM.)

What follows from "it is just a process":

- **Starts in milliseconds**, uses only the memory the process uses. No OS boot.
- **Shares the host kernel.** A Linux container cannot run a different kernel or load kernel modules, and a kernel exploit affects every container on the host. VMs give stronger isolation.
- **Lives exactly as long as its main process.** When PID 1 exits, the container stops, and its exit code becomes the container's exit code (practice: [Lab 01](../labs/01-container-exits-immediately/)).
- **PID 1 is special.** The kernel does not apply default signal actions to PID 1, so a process that does not explicitly handle `SIGTERM` will ignore `docker stop` until Docker gives up and sends `SIGKILL` after 10 seconds. See [CMD vs ENTRYPOINT](03-dockerfile-anatomy.md#cmd-vs-entrypoint).

## Volumes and bind mounts

Three places a container can write:

| Where | Syntax | Survives `docker rm`? | Managed by | Typical use |
| --- | --- | --- | --- | --- |
| Container's writable layer | (nothing) | No | Docker | Temp files, caches you can lose |
| **Named volume** | `-v pgdata:/var/lib/postgresql/data` | Yes | Docker (`/var/lib/docker/volumes/`) | Database files, uploads: production data |
| **Bind mount** | `-v "$PWD/html":/usr/share/nginx/html` | Yes (it is your host folder) | You | Config files, source code during development |

Also: `tmpfs` mounts (in memory, gone on stop) and **anonymous volumes** (a volume with a random name, created when an image declares `VOLUME` and you do not mount anything there; easy to lose track of).

Practice: [Usecase 04](../usecases/04-volumes-and-networks/).

## Networking in one page

- Each container gets its own network namespace: its own IP and its **own `localhost`**. `localhost` inside a container is that container, never the host and never another container.
- Containers on the same **user-defined network** reach each other **by name** through Docker's embedded DNS server (`127.0.0.11` inside the container). Compose creates one such network per project, so service names just work.
- The **default `bridge` network** (what plain `docker run` uses) has no name-based DNS. Containers there can only reach each other by IP.
- **Publishing** a port (`-p 8080:80`) is only for traffic from **outside** Docker into a container. Containers on the same network talk to each other's container ports directly, with no `-p`.
- Containers on **different** networks cannot reach each other at all. That is a feature: put the database on a `backend` network the public-facing proxy is not attached to.

```
 host :8080 ──publish──> web:80 ───(same network, by name)───> api:5000
                         │
                         └── localhost here = the web container itself
```

Practice: [Usecase 04](../usecases/04-volumes-and-networks/), [Lab 03](../labs/03-cant-reach-other-container/).

## Architecture: client, daemon, containerd, runc

```
 docker CLI ──REST API over /var/run/docker.sock──> dockerd
 (your shell)                                       │  images, volumes, networks, builds (BuildKit)
                                                    ▼
                                                containerd          (container lifecycle, image store)
                                                    │
                                                containerd-shim     (one per container, keeps it alive
                                                    │                if containerd restarts)
                                                  runc              (sets up namespaces + cgroups,
                                                    │                execs your process, then exits)
                                                    ▼
                                               your process (PID 1 in the container)
```

| Component | Job |
| --- | --- |
| `docker` (client) | Turns your command into API calls. Can talk to a remote daemon (`DOCKER_HOST`, `docker context`). |
| `dockerd` (daemon) | The Docker API, networking, volumes, build orchestration. Runs as root (unless rootless mode). |
| BuildKit | The build engine behind `docker build`. Parallel stages, better caching, `--mount=type=cache` and secrets. Default since Engine 23.0. |
| `containerd` | Industry-standard runtime manager, also used directly by Kubernetes. Pulls and stores images, supervises containers. |
| `runc` | Low-level OCI runtime: actually creates the namespaces and cgroups, then starts your process. |

Why it matters to you: the CLI is only a client. "Cannot connect to the Docker daemon" means the CLI is fine but `dockerd` is not running or you cannot open its socket. And because images follow the open **OCI** standard, the images you build here also run on Podman, containerd, and Kubernetes.

## Key terms

| Term | Meaning |
| --- | --- |
| **image** | Read-only template: layers + config |
| **container** | Running (or stopped) instance of an image, with a writable layer |
| **layer** | One filesystem diff, produced by `RUN`, `COPY` or `ADD` |
| **Dockerfile** | Build recipe for an image |
| **build context** | The directory (minus `.dockerignore`d files) sent to the builder; `COPY` can only read from it |
| **registry** | Server that stores images (Docker Hub, GHCR, ECR, a self-hosted `registry`) |
| **tag** | Movable, human-friendly name for an image version |
| **digest** | Immutable content hash of an image (`sha256:...`) |
| **volume** | Docker-managed storage that outlives containers |
| **bind mount** | A host path mounted into a container |
| **publish** | Map a host port to a container port (`-p 8080:80`) |
| **Compose project** | The set of containers, networks and volumes from one `docker-compose.yml`, prefixed with the project name |
| **OCI** | Open Container Initiative: the standard image and runtime formats Docker, Podman and Kubernetes share |
