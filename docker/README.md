# Docker

> Package an application with everything it needs into an image, then run it as an isolated container on any Linux host.

## What is it?

Docker is a tool for building and running **containers**. A container is an ordinary Linux process that the kernel has fenced off: it gets its own view of the filesystem, its own network interfaces, its own process list, and limits on how much CPU and memory it may use. From the inside it looks like a small, private machine. From the outside it is just a process.

What goes inside that fence is defined by an **image**: a read-only bundle of files (an operating system userland, your runtime, your code, your config) plus some metadata such as which command to start. You build an image once from a `Dockerfile`, push it to a registry, and every machine that pulls it runs exactly the same bytes. "Works on my machine" becomes "works on every machine that has Docker".

**Docker Compose** sits on top: a single `docker-compose.yml` file describes several containers, the networks between them, and the volumes they keep data in, so you can start a whole stack with one command.

## Why use it?

- Ship an application and all of its dependencies as one versioned artifact (the image)
- Run many services side by side on one host without their dependencies fighting each other
- Start a complete development stack (app, database, cache, proxy) with `docker compose up`
- Reproducible builds: the same `Dockerfile` produces the same environment in CI, on a laptop, and in production
- Throw-away environments: try a tool, delete the container, nothing is left on your host

## Where you will use this

Every other section of this repo runs on Docker Compose. Once you finish this section, all of these will make sense line by line:

- [Nginx](../nginx/) · [Caddy](../caddy/) · [HAProxy](../haproxy/) · [Traefik](../traefik/) (Traefik even reads its routing rules from Docker labels)

## When NOT to use it

- **You want no daemon and rootless by default.** [Podman](https://podman.io/) runs the same images with a CLI that is almost a drop-in replacement (`alias docker=podman`), without a long-running root daemon. See the note in [Install](docs/01-install.md#podman-the-daemonless-alternative).
- **You need to run containers across many hosts** with automatic rescheduling, rolling deploys, and autoscaling. That is an orchestrator's job: [Kubernetes](https://kubernetes.io/docs/home/) (or a managed platform built on it). Docker on one host is still how you build and test the images it runs.
- **You need a full separate kernel** (a different OS, kernel modules, hard multi-tenant isolation from untrusted code). Containers share the host kernel; use a virtual machine.
- **A single static binary or a system package already does the job** and you only have one server. A systemd unit can be simpler than an image pipeline.

## 5-minute quick start

```sh
docker run --rm hello-world
```

If that prints "Hello from Docker!", your install works. Now run a real web server:

```sh
docker run --rm -p 8080:80 nginx:stable-alpine
```

In another terminal:

```sh
curl http://localhost:8080
```

You get the "Welcome to nginx!" page. Press `Ctrl+C` to stop; `--rm` deletes the container on exit, so nothing is left behind.

Docker not installed yet? Start with [Install](docs/01-install.md).

## Learning path

| Step | Read / run | Level |
| --- | --- | --- |
| 1 | [Install](docs/01-install.md) | 🟢 |
| 2 | [Core concepts](docs/02-core-concepts.md) | 🟢 |
| 3 | [Usecase 01 — Your first container](usecases/01-first-container/) | 🟢 |
| 4 | [Dockerfile anatomy](docs/03-dockerfile-anatomy.md) | 🟢 |
| 5 | [Usecase 02 — Build an image](usecases/02-build-an-image/) | 🟢 |
| 6 | [Lab 01 — Container exits immediately](labs/01-container-exits-immediately/) | 🟢 |
| 7 | [Operations](docs/04-operations.md) | 🟡 |
| 8 | [Usecase 03 — Multi-stage builds, small images](usecases/03-multi-stage-small-images/) | 🟡 |
| 9 | [Lab 04 — Slow builds](labs/04-slow-builds/) | 🟡 |
| 10 | [Usecase 04 — Volumes and networks](usecases/04-volumes-and-networks/) | 🟡 |
| 11 | [Lab 02 — Data lost on recreate](labs/02-data-lost-on-recreate/) | 🟡 |
| 12 | [Lab 03 — Can't reach the other container](labs/03-cant-reach-other-container/) | 🟡 |
| 13 | [Usecase 05 — Full stack with Compose](usecases/05-compose-full-stack/) | 🟡 |
| 14 | [Troubleshooting](docs/05-troubleshooting.md) | 🔴 |

## Usecases

| # | Usecase | Level |
| --- | --- | --- |
| 01 | [Your first container](usecases/01-first-container/) | 🟢 |
| 02 | [Build an image](usecases/02-build-an-image/) | 🟢 |
| 03 | [Multi-stage builds, small images](usecases/03-multi-stage-small-images/) | 🟡 |
| 04 | [Volumes and networks](usecases/04-volumes-and-networks/) | 🟡 |
| 05 | [Full stack with Compose](usecases/05-compose-full-stack/) | 🟡 |

Planned: private registry, BuildKit secrets and cache mounts, multi-platform builds (`buildx`), rootless mode, image scanning.

## Labs

| # | Lab | Level |
| --- | --- | --- |
| 01 | [Container exits immediately](labs/01-container-exits-immediately/) | 🟢 |
| 02 | [Data lost on recreate](labs/02-data-lost-on-recreate/) | 🟡 |
| 03 | [Can't reach the other container](labs/03-cant-reach-other-container/) | 🟡 |
| 04 | [Slow builds](labs/04-slow-builds/) | 🟡 |

Every image built in this section is named `learn-docker/...`, so you can list and remove them all at once:

```sh
docker images --filter reference='learn-docker/*'
docker image rm $(docker images -q --filter reference='learn-docker/*')
```

See also: [cheatsheet](cheatsheet.md) · [resources](resources.md)
