# 04 — Volumes and Networks

**Level:** 🟡 Intermediate · **Time:** ~25 min

## Goal

See with your own eyes which data survives a container being removed (writable layer vs named volume vs bind mount), and which containers can reach each other (default bridge vs user-defined networks, and isolation between networks).

## Diagram

```
 Part 1: storage                               Part 2: networks

 writer container                               host :8080
 ├─ /scratch  (writable layer)  lost on rm          │
 ├─ /named ──> volume app-data  kept                ▼
 └─ /bind  ──> ./hostdata       kept        client ──frontend──> web ──backend──> api
                                            client ─────────── X ───────────────> api
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | `writer` (storage demo), `web`, `api`, `client` (network demo) |
| `hostdata/` | Host folder bind-mounted into `writer` at `/bind` |
| `verify.sh` | Recreates `writer` once and checks what survived, then checks who can reach whom |

## Run

```sh
docker compose up -d
docker compose ps
```

## Part 1: where does data survive?

On every start, `writer` appends the current date to `starts.log` in three places: its own filesystem (`/scratch`), a named volume (`/named`), and a bind-mounted host folder (`/bind`).

```sh
docker compose exec writer sh -c 'wc -l /scratch/starts.log /named/starts.log /bind/starts.log'
```

All three have 1 line. Now **recreate** the container. This is what happens on `docker compose down` + `up`, on `up` after any config change, or after `docker rm`:

```sh
docker compose up -d --force-recreate writer
docker compose exec writer sh -c 'wc -l /scratch/starts.log /named/starts.log /bind/starts.log'
```

| Path | Lines now | Why |
| --- | --- | --- |
| `/scratch/starts.log` | 1 | The old container's writable layer was deleted with it. The new container started from the clean image. |
| `/named/starts.log` | 2 | The named volume `learn-docker-04_app-data` is independent of any container. It was detached and re-attached. |
| `/bind/starts.log` | 2 | It is a file on your host. |

The bind-mounted file is right there in this folder:

```sh
cat hostdata/starts.log
ls -l hostdata/starts.log       # on Linux: owned by root, because the container ran as root
```

And the named volume is something Docker manages:

```sh
docker volume ls
docker volume inspect learn-docker-04_app-data      # "Mountpoint" is under /var/lib/docker/volumes/
```

### Named volume or bind mount?

| | Named volume | Bind mount |
| --- | --- | --- |
| Syntax | `app-data:/named` (a name) | `./hostdata:/bind` (a path, starting with `.` or `/`) |
| Where the data lives | `/var/lib/docker/volumes/<name>/_data`, managed by Docker | Exactly the host path you gave |
| Created when missing? | Yes, empty (pre-filled with the image's contents at that path, if any) | Docker creates the folder, owned by root. Better to create it yourself. |
| File ownership | Initialized from the image's directory: works well with non-root containers | Host UIDs as-is: frequent permission problems |
| Performance on Docker Desktop | Fast (inside the VM) | Slower (crosses from macOS/Windows into the VM) |
| Use for | Databases, uploads, anything the app owns | Config files you edit, source code during development |

Rule of thumb: **data the app owns goes in a named volume; files you edit go in a bind mount.**

### Volumes outlive `down`, until you delete them

```sh
docker compose down                     # containers and networks gone, volume kept
docker volume ls | grep learn-docker-04 # still there
docker compose up -d                    # writer appends again: /named now has 3 lines
```

> **Warning:** `docker compose down -v` deletes the named volumes of this project, and the data in them, without asking. With a database, that is your database. Only use `-v` when you want a clean slate (it is fine at the end of this usecase).

## Part 2: who can talk to whom?

### The default bridge network has no DNS

Plain `docker run` without `--network` puts containers on the built-in `bridge` network. Containers there can reach each other only by IP address, not by name. Try it (these containers are outside the Compose project):

```sh
docker run -d --name learn-docker-04-a nginx:stable-alpine
docker run --rm alpine:3.20 wget -qO- -T 3 http://learn-docker-04-a
```

```
wget: bad address 'learn-docker-04-a'
```

By IP it works, but IPs change every time a container is recreated, so this is not something to build on:

```sh
ip=$(docker inspect -f '{{.NetworkSettings.IPAddress}}' learn-docker-04-a)
docker run --rm alpine:3.20 wget -qO- -T 3 "http://$ip" | head -n 4
```

### A user-defined network has DNS

```sh
docker network create learn-docker-04-demo
docker network connect learn-docker-04-demo learn-docker-04-a
docker run --rm --network learn-docker-04-demo alpine:3.20 wget -qO- -T 3 http://learn-docker-04-a | head -n 4
```

Now the name resolves. On user-defined networks Docker runs an embedded DNS server (`127.0.0.11` inside each container) that answers with the current IP of each container name (and each Compose service name).

**Compose always creates a user-defined network** for each project (`<project>_default` if you declare none). That is why service names just work in every other section of this repo.

### Two networks: isolation by design

This project declares two networks. `web` is on both, `client` only on `frontend`, `api` only on `backend`.

```sh
docker compose exec client wget -qO- -T 3 http://web/ | head -n 4    # works: shared network "frontend"
docker compose exec web wget -qO- -T 3 http://api/                   # works: shared network "backend"
docker compose exec client wget -qO- -T 3 http://api/                # fails: no shared network
```

The last one fails with `wget: bad address 'api'`: `client` cannot even resolve the name, let alone connect. This is how you keep a database reachable for the app but not for the public-facing proxy: put them on separate networks and connect only what must talk.

See who is on which network:

```sh
docker network ls
docker network inspect learn-docker-04_backend -f '{{range .Containers}}{{.Name}} {{end}}'
```

### Published vs not published

Only `web` has `ports:`. Containers reach `api:80` directly over the `backend` network; **no `ports:` is needed for container-to-container traffic.** `ports:` is only for traffic coming from outside Docker (your host, the internet). `docker port` shows what is published:

```sh
docker compose port web 80       # 0.0.0.0:8080
docker port $(docker compose ps -q api)   # nothing
```

And `writer` uses `network_mode: none`: it has only a loopback interface.

```sh
docker compose exec writer ip addr       # only "lo"
```

## Verify

```sh
./verify.sh
```

It recreates `writer` once (that is the experiment) and checks: named volume and bind mount gained a line, the writable layer started over, and the network reachability shown above.

## Gotchas

- `./hostdata:/bind` is a bind mount; `hostdata:/bind` (no `./`) would be a **named volume** called `hostdata`. One character changes the meaning.
- Mounting anything over a path **hides** what the image had there. Mount a bind mount over `/usr/share/nginx/html` and the default page disappears.
- A new empty named volume is pre-filled with whatever the image has at that path. A bind mount is never pre-filled.
- Files created through a bind mount on Linux get the container user's UID. Root in the container means root-owned files in your folder (you can still delete them here, since the folder is yours).
- Service names resolve only for containers on a shared network, and only while the target container is running.
- Two different Compose projects (two folders) have two different default networks. To connect them, declare a shared network with `external: true`.

## Try next

- Add `api` to the `frontend` network too and repeat the `client → api` test.
- Make the bind mount read-only (`./hostdata:/bind:ro`), recreate `writer`, and read its logs.
- Give the named volume a fixed name independent of the project: under `volumes:`, `app-data: { name: learn-docker-shared }`.
- Back up a named volume using a throw-away container: `docker run --rm -v learn-docker-04_app-data:/data -v "$PWD":/backup alpine:3.20 tar czf /backup/app-data.tgz -C /data .`

## Clean up

Remove the demo containers and network from Part 2:

```sh
docker rm -f learn-docker-04-a
docker network rm learn-docker-04-demo
```

Remove the project. This **deletes the named volume and its data** (fine here):

```sh
docker compose down -v
rm -f hostdata/starts.log app-data.tgz
```
