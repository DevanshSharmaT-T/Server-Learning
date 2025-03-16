# Troubleshooting

First steps, always:

```sh
docker ps -a                                   # is it running? what was the exit code?
docker logs <container>                        # what did the process say before it died?
docker inspect -f '{{.State.ExitCode}} {{.State.OOMKilled}} {{.State.Error}}' <container>
docker compose config                          # in a Compose project: what config is really used?
```

Error messages below are quoted as Docker prints them. Wording shifts a little between Docker versions, and many are wrapped in a longer prefix such as `docker: Error response from daemon: ...`, so search for the distinctive part.

---

## `permission denied while trying to connect to the Docker daemon socket at unix:///var/run/docker.sock`

Usually followed by `... dial unix /var/run/docker.sock: connect: permission denied`. Newer CLIs may say "Docker API" instead of "Docker daemon socket".

**Cause:** Your user cannot open the daemon's socket. Only root and members of the `docker` group can.

**Fix:**

```sh
sudo usermod -aG docker "$USER"
# then log out and back in, or: newgrp docker
id -nG          # "docker" must be in the list
```

Adding yourself to the group does nothing for shells that were already open. If it still fails after logging in again, check the socket: `ls -l /var/run/docker.sock` should show group `docker`.

Remember the group is root-equivalent (see [Install](01-install.md#run-docker-without-sudo-and-what-that-really-means)). Do not "fix" this with `chmod 666 /var/run/docker.sock`: that gives every user on the machine root.

---

## `Cannot connect to the Docker daemon at unix:///var/run/docker.sock. Is the docker daemon running?`

**Cause:** Different from the one above: the socket is not there or nobody is listening. The daemon is stopped, crashed, or (Docker Desktop) the app is not started. It also appears when `DOCKER_HOST` or the current `docker context` points somewhere else.

**Fix:**

```sh
sudo systemctl status docker          # Linux: is it running?
sudo systemctl start docker
sudo journalctl -u docker -n 50       # why it failed to start (often a typo in /etc/docker/daemon.json)
docker context ls                     # the starred context is the one in use
echo "$DOCKER_HOST"                   # should usually be empty
```

---

## `Bind for 0.0.0.0:8080 failed: port is already allocated`

**Cause:** Another **container** already publishes host port 8080. Often a leftover from a previous usecase in this repo.

**Fix:**

```sh
docker ps --filter publish=8080        # which container holds it
docker rm -f <that-container>          # or: cd to its folder and docker compose down
```

A similar message, `listen tcp4 0.0.0.0:8080: bind: address already in use`, means a **non-Docker** process on the host holds the port. Find it with `sudo ss -ltnp | grep ':8080 '`, then stop it or publish a different host port (`-p 8081:80`).

---

## `Conflict. The container name "/web" is already in use by container "..."`

**Cause:** `docker run --name web` when a container named `web` exists, even a stopped one.

**Fix:** `docker rm -f web`, or use `--rm` on throw-away containers so they clean themselves up.

---

## Container exits immediately

`docker ps` shows nothing; `docker ps -a` shows `Exited (N) ...`. The exit code is your first clue:

| Exit code | Meaning | Typical cause |
| --- | --- | --- |
| `0` | Main process finished successfully | Nothing kept running in the foreground: a server that daemonizes (`nginx` without `daemon off;`), a script that starts the app with `&` and ends, or a CMD that is just a one-shot command |
| `1` | Generic application error | Read `docker logs`: missing env var, bad config, cannot connect to the database |
| `2` | Misuse / usage error (convention, not guaranteed) | Wrong arguments; Python uses 2 for "can't open file" |
| `125` | Docker itself failed to run the container | Bad `docker run` flag, invalid option; the error is printed by the CLI, not in the logs |
| `126` | Command found but could not be executed | Script without the executable bit, or a directory given as the command |
| `127` | Command not found | Typo in `CMD`/`ENTRYPOINT`, binary not installed in this image, or the wrong `PATH` |
| `137` | Killed with `SIGKILL` (128 + 9) | Out of memory (check `OOMKilled`), `docker kill`, or `docker stop` timed out because the app ignored `SIGTERM` |
| `143` | Terminated with `SIGTERM` (128 + 15) | Normal for `docker stop` when the app exits on `SIGTERM` without catching it |

Codes above 128 are always "killed by signal (code − 128)".

For 126 and 127, the runtime often reports the problem directly, for example:

```
exec: "pyhton": executable file not found in $PATH
exec: "./start.sh": permission denied
```

**Debug steps:**

```sh
docker logs <container>                                    # what it printed
docker inspect -f '{{json .Config.Cmd}} {{json .Config.Entrypoint}}' <image>   # what it tried to run
docker run --rm -it --entrypoint sh <image>                # get a shell in the same image, run the command yourself
```

`docker exec` does not work on an exited container; `docker run --entrypoint sh` (or `docker compose run --rm <service> sh`) starts a fresh one you can poke around in.

Practice: [Lab 01](../labs/01-container-exits-immediately/).

---

## Container stops only after 10 seconds, exit code 137

**Cause:** `docker stop` sent `SIGTERM`, nothing reacted, and Docker sent `SIGKILL` after the timeout. Either the main process is a shell (shell-form `CMD`, or a wrapper script without `exec`) that does not forward signals, or the app runs as PID 1 without a `SIGTERM` handler.

**Fix:** Exec-form `CMD ["app"]`, `exec app` at the end of wrapper scripts, handle `SIGTERM` in the app, or add `--init` (`init: true` in Compose). See [PID 1 and signals](03-dockerfile-anatomy.md#pid-1-and-signals).

---

## `no space left on device`

Appears at the end of pull, build, or app errors (`write /var/lib/...: no space left on device`).

**Cause:** The filesystem holding `/var/lib/docker` is full (on Docker Desktop: the VM's virtual disk). Typical culprits: old images, build cache, unbounded container logs, unused volumes.

**Fix:**

```sh
df -h /var/lib/docker            # Linux: confirm which filesystem is full
docker system df                 # what Docker is using, and what is reclaimable
docker builder prune             # build cache: safe, just slower next build
docker image prune               # dangling images: safe
docker container prune           # stopped containers: their non-volume data is lost
```

> Only after reading [the prune table](04-operations.md#prune-commands): `docker system prune -a` and any volume prune can delete data and images you still want.

Then stop it happening again: cap logs (`max-size` in [Operations](04-operations.md#logs-where-they-go)) and prune build cache regularly on CI machines. If `df` shows free blocks but writes still fail, check inodes with `df -i`.

---

## `toomanyrequests: You have reached your pull rate limit.`

The message continues with a link about increasing the limit.

**Cause:** Docker Hub limits how many image pulls an IP address (anonymous) or account can make in a time window. Shared IPs (offices, CI runners, NAT) hit it fast.

**Fix:**

- `docker login` (a free account gets a higher limit than anonymous pulls).
- Stop pulling what you already have: avoid `--pull always` and `docker compose pull` in loops; pin tags so caches are reused.
- In CI, use a registry mirror / pull-through cache (`registry-mirrors` in `daemon.json`) or your cloud provider's mirror of official images.

Current limits: see Docker Hub's usage documentation in [resources](../resources.md).

---

## `manifest unknown` / `pull access denied`

```
manifest for nginx:stabel-alpine not found: manifest unknown: manifest unknown
```

**Cause:** The repository exists but that **tag** does not (typo, or a version that was never published or was removed).

```
pull access denied for learn-docker/02-app, repository does not exist or may require 'docker login'
```

**Cause:** The **repository** does not exist on the registry, it is private and you are not logged in, or it is a local-only image name that Docker tried to pull because it was not found locally (common in Compose when `image:` is set but the image was never built: run `docker compose build` or `up --build`).

**Fix:** Check the exact tag on the registry's web page (Docker Hub lists all tags), check spelling, `docker login <registry>` for private images.

A related one: `no matching manifest for linux/arm64/v8 in the manifest list entries` means the tag exists but has no build for your CPU architecture. See the next section.

---

## `exec format error`

```
exec /usr/local/bin/app: exec format error
```

Seen in `docker logs`, and the container exits right away (often with code 1 or 255).

**Cause:** The binary in the image was built for a different CPU architecture than the host. Classic case: an image built on an Apple silicon Mac (`linux/arm64`) deployed to an `amd64` server, or the reverse. Docker may have warned on pull or run:

```
WARNING: The requested image's platform (linux/arm64) does not match the detected host platform (linux/amd64) and no specific platform was requested
```

(the exact platform strings vary). A script without a valid `#!` shebang line, or saved with Windows `CRLF` line endings, can produce the same error.

**Fix:**

```sh
docker image inspect -f '{{.Os}}/{{.Architecture}}' <image>   # what you have
uname -m                                                      # what the host is (x86_64 = amd64, aarch64 = arm64)
docker build --platform linux/amd64 -t myapp .                # build for the target explicitly
docker buildx build --platform linux/amd64,linux/arm64 -t registry/myapp:1.0 --push .   # one tag, both architectures
```

Building for another architecture runs under QEMU emulation and is slow; for compiled languages, prefer cross-compiling in the build stage (Go: `GOARCH=$TARGETARCH`).

---

## Containers cannot find each other by name

Symptoms, depending on the client inside the container:

```
wget: bad address 'db'                                   # BusyBox (Alpine)
Name or service not known                                # glibc-based images (Debian, Ubuntu)
Name does not resolve                                    # musl-based images (Alpine) in most languages
could not translate host name "db" to address: ...       # PostgreSQL clients
```

**Cause, in order of likelihood:**

1. **The containers are not on the same network.** Two Compose files are two projects, each with its own default network. Or the services list different `networks:`.
2. **They are on the default `bridge` network** (plain `docker run` without `--network`). That network has no name-based DNS.
3. **Typo, or you used the container name pattern** wrong. In Compose, use the **service name** (`db`), not `myproject-db-1`.
4. The target container is not running (DNS entries exist only for running containers).

**Fix:**

```sh
docker network ls
docker network inspect <network> -f '{{range .Containers}}{{.Name}} {{end}}'   # who is on it
docker inspect -f '{{json .NetworkSettings.Networks}}' <container>              # which networks it joined
docker network create appnet && docker network connect appnet <container>        # plain docker: join a shared user-defined network
```

In Compose, list the shared network under both services, or for separate projects declare it `external: true` in one of them.

Practice: [Usecase 04](../usecases/04-volumes-and-networks/), [Lab 03](../labs/03-cant-reach-other-container/).

---

## `Connection refused` to `localhost` (or `127.0.0.1`) from inside a container

**Cause:** Inside a container, `localhost` is **that container**. Your app tries `localhost:5432` expecting the database, but the database is in another container (or on the host), so nothing listens there.

**Fix:**

| You want to reach | Use |
| --- | --- |
| Another container in the same Compose project | Its service name: `db:5432` |
| A service on the host, from Docker Desktop | `host.docker.internal:5432` |
| A service on the host, from Docker Engine on Linux | Add `--add-host=host.docker.internal:host-gateway` (Compose: `extra_hosts: ["host.docker.internal:host-gateway"]`), and make the host service listen on an address the container can reach, not only `127.0.0.1` |

Make addresses configurable (`DATABASE_HOST` env var) instead of hard-coding `localhost`.

Practice: [Lab 03](../labs/03-cant-reach-other-container/).

---

## Reachable inside the container, but not from the host

`docker exec web wget -qO- http://localhost:8000` works, `curl http://localhost:8080` from the host does not (`Connection refused` or `Empty reply from server`).

**Causes:**

1. **No port published.** `docker port <container>` prints nothing. `EXPOSE` alone does not publish; add `-p 8080:8000`.
2. **Wrong container port in the mapping.** `-p 8080:80` while the app listens on `8000`.
3. **The app listens on `127.0.0.1` inside the container.** Published traffic arrives on the container's `eth0`, not its loopback. Bind to `0.0.0.0` (Flask: `--host 0.0.0.0`, many dev servers default to `127.0.0.1`).

```sh
docker exec <container> netstat -tln     # BusyBox images; or: ss -tln
# 127.0.0.1:8000  -> only loopback: not reachable via -p
# 0.0.0.0:8000    -> correct
```

---

## Data disappeared after `docker compose up` or `docker rm`

**Cause:** It was written to the container's writable layer, or to a volume mounted at a different path than where the app writes. Recreating a container (which `up` does whenever config changes) starts from a clean writable layer.

**Fix:** Find where the app writes (`docker diff <container>` lists changed files), then mount a named volume **at that exact path**. Practice: [Lab 02](../labs/02-data-lost-on-recreate/).

---

## Bind-mounted files: `Permission denied`, or files owned by root on the host

**Cause:** Bind mounts use host UIDs as-is. A container running as UID 10001 cannot write to a host directory owned by your user (UID 1000), and a container running as root creates files on your host owned by root.

**Fix:** Run the container with your UID for development (`--user "$(id -u):$(id -g)"`, Compose `user: "1000:1000"`), adjust ownership of the host directory, or use a named volume instead (Docker initializes a new, empty named volume with the ownership of the directory in the image). On SELinux hosts (Fedora, RHEL), add `:z` or `:Z` to the mount.

---

## Build changes have no effect

**Causes, in order of likelihood:**

1. **You ran `docker compose up -d` without `--build`.** Compose reuses the existing image. Use `docker compose up -d --build`.
2. **The file is excluded by `.dockerignore`**, or is outside the build context.
3. **A cached layer.** Steps that do not depend on changed files are reused (that is the point). If a `RUN` fetches something from the network, its cache does not know the remote changed: `docker build --no-cache`.
4. **You are running a different tag** than you built. `docker images` and compare IDs with `docker inspect -f '{{.Image}}' <container>`.

Practice: [Lab 04](../labs/04-slow-builds/).

---

## `dependency failed to start: container ... is unhealthy`

**Cause:** Compose waited for a service with `depends_on: condition: service_healthy`, and that service's health check kept failing.

**Fix:**

```sh
docker compose ps                                          # which service is unhealthy
docker inspect -f '{{json .State.Health}}' <container>     # last health check outputs and exit codes
```

The `Log` entries in the health state show the health command's own output. Common causes: the check uses a tool not in the image (`curl` in a slim image), the check runs before the service is ready (increase `start_period`), or the check targets the wrong port.
