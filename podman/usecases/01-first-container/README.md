# 01 — Your First Container

**Level:** 🟢 Beginner · **Time:** ~20 min

## Goal

Pull an image, run containers, publish a port, read logs, and see what is (and is not) running on the server while a container runs. If you know Docker, most commands are the same; the difference is underneath: **no daemon**.

## Diagram

```
 ┌─ container box (debian:13) ──────────────────────────────────────────────┐
 │ PID 1: systemd                                                           │
 │                                                                          │
 │  you: podman run -d ... ──> podman (exits when done)                     │
 │                               │ starts                                   │
 │                               v                                          │
 │                            conmon ──> crun ──> nginx (the container)     │
 │                            (one per container, stays)                    │
 │                                                                          │
 │  curl 127.0.0.1:8080 ──> nftables port forward ──> nginx :80             │
 │  images, containers: /var/lib/containers/storage                         │
 └──────────────────────────────────────────────────────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `Dockerfile` | Debian with systemd and Podman, same base as every setup here ([Install](../../docs/01-install.md)) |
| `docker-compose.yml` | One service, `box`: privileged, volumes for container storage |
| `verify.sh` | Runs throwaway containers and checks pull, run, ports, logs, conmon |

## Run

```sh
docker compose up -d --build
docker compose exec box bash
```

Every command below runs **inside** the box, as root. Rootless Podman, as an ordinary user, is [usecase 02](../02-rootless/).

## Walkthrough

### Look around

```sh
podman version
podman info | less          # storage driver, runtime (crun), network backend (netavark), cgroup version
podman ps -a                # nothing yet
podman images               # nothing yet
```

### Run a container

```sh
podman run --rm docker.io/library/alpine:3.21 cat /etc/os-release
```

The first run pulls the image, the next ones start in well under a second. `--rm` removes the container when it exits.

Always write the **full image name**: registry, namespace, name, tag. `docker run alpine` means Docker Hub because Docker has only one default registry. Podman has none by default: `alpine` works only because Debian ships an alias for it, `nginx` does not ([Lab 01](../../labs/01-short-name/)).

```sh
cat /etc/containers/registries.conf.d/shortnames.conf | grep -E 'alpine|nginx'
```

### A web server in the background

```sh
podman run -d --name web -p 8080:80 docker.io/library/nginx:stable-alpine
podman ps
curl -s http://127.0.0.1:8080/ | head -4
podman logs web             # the access log line for your curl
podman logs -f web          # follow, Ctrl+C to stop
```

| Flag | Meaning |
| --- | --- |
| `-d` | Detached: start it and return |
| `--name web` | Otherwise Podman picks a random name |
| `-p 8080:80` | Port 8080 of the box to port 80 of the container |

Same flags as `docker run`. Podman deliberately keeps the Docker CLI: most `docker` commands work with `podman` in their place ([Docker to Podman](../../docs/06-docker-to-podman.md)).

### Inside the container

```sh
podman exec -it web sh      # a shell in the container; exit to leave
podman exec web nginx -v
podman top web              # its processes, as the container sees them
podman inspect web --format '{{.State.Pid}} {{.NetworkSettings.IPAddress}}'
```

### Where is the daemon?

With Docker, every container is a child of `dockerd` (through `containerd`). Look for Podman's equivalent:

```sh
ps -eo pid,ppid,user,cmd --forest | grep -v ' \[' | less
pgrep -a podman             # nothing: no podman process is running
pgrep -a conmon             # one per running container
```

```
  ... /usr/bin/conmon --api-version 1 -c 4f1c... -u 4f1c... -r /usr/bin/crun ...
  ...  \_ nginx: master process nginx -g daemon off;
  ...      \_ nginx: worker process
```

| Process | Role |
| --- | --- |
| `podman` | The command you ran. It sets up storage and network, starts conmon, and exits |
| `conmon` | Container monitor, one per container: holds the logs and the exit code, keeps the terminal open |
| `crun` | The OCI runtime: creates the namespaces and cgroup, starts the process, then exits |
| `nginx` | Your container's process, a child of conmon |

Nothing sits between you and the container that could crash or must be upgraded with downtime for all containers. Podman commands read their state from `/var/lib/containers/storage` and `/run/containers/storage`, not from a server.

### Stop, start, remove

```sh
podman stop web             # SIGTERM, then SIGKILL after 10 s
podman ps -a                # Exited (0)
podman start web
podman rm -f web            # stop and remove
podman image ls
podman image rm docker.io/library/nginx:stable-alpine
```

### Restart after reboot?

```sh
podman run -d --name web2 --restart=always -p 8080:80 docker.io/library/nginx:stable-alpine
```

With Docker, `dockerd` restarts such containers at boot. Podman has no daemon to do it. `--restart=always` restarts it when its process exits, and at boot only if the `podman-restart.service` unit is enabled (it is not, by default on Debian). The real answer for "start at boot" is a systemd unit made by **Quadlet**: [usecase 05](../05-quadlet/).

```sh
podman rm -f web2
```

## Verify

```sh
./verify.sh
```

It pulls alpine and nginx on its first run, so give it a minute.

## Gotchas

- **`Error: short-name "nginx:stable-alpine" did not resolve to an alias and no unqualified-search registries are defined in "/etc/containers/registries.conf"`**: write `docker.io/library/nginx:stable-alpine`.
- **Docker Hub rate limits** apply to Podman too. Every setup in this section has its own storage volume and pulls again; `docker compose down` without `-v` keeps the images for the next start.
- **Root's containers and alice's containers are separate.** `podman ps` as root does not show containers of other users, and the other way round. Each user has their own storage.
- **`podman` and `docker` on one machine** do not see each other's images or containers.

## Try next

- `podman run -it --rm docker.io/library/alpine:3.21 sh`, then `ps` inside: the shell is PID 1 of the container.
- `podman stats` while a second shell runs `while true; do curl -s -o /dev/null http://127.0.0.1:8080/; done`.
- `podman events` in a second shell (`docker compose exec box bash`), then start and stop a container in the first.
- `systemd-cgls`: find the `libpod-*.scope` of the container next to `conmon`.

## Clean up

```sh
docker compose down          # keeps the pulled images in the volume
docker compose down -v       # removes them too
```
