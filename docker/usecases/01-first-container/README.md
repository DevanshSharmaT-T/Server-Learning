# 01 — Your First Container

**Level:** 🟢 Beginner · **Time:** ~15 min

## Goal

Run a web server in a container in the background, reach it from your browser, read its logs, run a command inside it, then stop and remove it cleanly.

## Why no `docker-compose.yml` here?

Every other usecase in this repo starts with `docker compose up`. This one deliberately uses plain `docker` commands, because Compose is only a convenient way of writing these same flags into a file. Once you have typed `-d`, `-p` and `--name` by hand, every line of a compose file maps to something you have already done:

| You type here | In a compose file |
| --- | --- |
| `docker run -d` | `docker compose up -d` |
| `--name learn-docker-01` | the service name (`web:`) |
| `-p 8080:80` | `ports: ["8080:80"]` |
| `nginx:stable-alpine` | `image: nginx:stable-alpine` |
| `docker logs`, `docker exec` | `docker compose logs`, `docker compose exec` |

## Diagram

```
 your host                                    container "learn-docker-01"
 ─────────                                    ───────────────────────────
 curl localhost:8080 ──-p 8080:80──────────>  nginx listening on :80
 docker logs learn-docker-01  <──stdout────   access log lines
 docker exec learn-docker-01 sh ──────────>   a shell inside it
```

## Files

| File | Purpose |
| --- | --- |
| `README.md` | The commands to type, step by step |
| `verify.sh` | Checks the end state of step 5 |

## Run

### 1. A container in the foreground

```sh
docker run nginx:stable-alpine
```

Docker pulls the image (first time only), creates a container, and attaches your terminal to it. You see Nginx's startup messages. Nothing can reach it yet: no port is published. Press `Ctrl+C`; that sends `SIGINT` and the container stops.

The container still exists, stopped:

```sh
docker ps          # running containers: nothing
docker ps -a       # all containers: one "Exited (0)" with a random name like "eager_turing"
```

Remove it using the random name (or the ID) from that list:

```sh
docker rm <name-or-id>
```

### 2. `--rm`: clean up automatically

```sh
docker run --rm nginx:stable-alpine
```

`Ctrl+C` again, then `docker ps -a`: nothing left over. Use `--rm` for every throw-away container.

### 3. Background, named, published

```sh
docker run -d --name learn-docker-01 -p 8080:80 nginx:stable-alpine
```

| Flag | Meaning |
| --- | --- |
| `-d` | Detached: run in the background, print the container ID, give you the prompt back |
| `--name learn-docker-01` | A name you choose, so later commands do not need the ID. Names are unique per host. |
| `-p 8080:80` | Publish: **host** port 8080 forwards to **container** port 80. Order is always `host:container`. |

```sh
docker ps
curl http://localhost:8080
```

`docker ps` shows `0.0.0.0:8080->80/tcp` in the PORTS column. The `curl` returns the "Welcome to nginx!" page. Open <http://localhost:8080> in a browser too.

### 4. Logs

```sh
docker logs learn-docker-01
docker logs -f learn-docker-01      # follow; Ctrl+C stops following, not the container
```

Each request appears as an access log line. Docker collects whatever the main process writes to stdout and stderr; the Nginx image links its log files there on purpose.

### 5. Run commands inside: `exec`

```sh
docker exec learn-docker-01 nginx -v
docker exec -it learn-docker-01 sh
```

The second command gives you a shell **inside** the running container (`-i` keeps input open, `-t` gives it a terminal). Look around:

```sh
hostname                       # the container ID, not your machine's name
ps                             # only the container's processes; nginx master is PID 1
ls /usr/share/nginx/html
exit
```

Now change something inside the container:

```sh
docker exec learn-docker-01 sh -c 'echo "Hello from inside the container" > /usr/share/nginx/html/hello.html'
curl http://localhost:8080/hello.html
docker diff learn-docker-01        # A = added, C = changed: your file is listed
```

`hello.html` lives only in this container's **writable layer**. Keep that in mind for step 7.

## Verify

```sh
./verify.sh
```

It checks the state at the end of step 5: the container is running under its name, port 8080 is published, Nginx answers, your `hello.html` is served, the logs contain requests, and `exec` works.

## Walkthrough: what happened in step 3

1. The CLI asked the daemon to create a container from `nginx:stable-alpine` (already pulled in step 1).
2. The daemon set up namespaces (its own PIDs, network, filesystem view), a writable layer on top of the image, and a virtual network interface on Docker's default `bridge` network.
3. `-p 8080:80` added a forwarding rule on the host: traffic to host port 8080 goes to the container's port 80.
4. The image's default command (`nginx -g 'daemon off;'`) started as PID 1 inside the container. As long as that process runs, the container runs.

See the default command and exposed port recorded in the image:

```sh
docker image inspect -f '{{json .Config.Cmd}} {{json .Config.ExposedPorts}}' nginx:stable-alpine
```

## Stop, start, remove

Continue after `verify.sh` has passed.

### 6. Stop and start

```sh
docker stop learn-docker-01        # SIGTERM, then up to 10s for a graceful exit
docker ps -a                       # Exited (0)
docker start learn-docker-01
curl http://localhost:8080/hello.html    # still there: same container, same writable layer
```

### 7. Remove, and what that deletes

```sh
docker rm -f learn-docker-01                                 # -f: stop it first if running
docker run -d --name learn-docker-01 -p 8080:80 nginx:stable-alpine
curl -i http://localhost:8080/hello.html                     # 404: the new container has a fresh writable layer
```

Stopping keeps a container's files; **removing** it deletes them. Anything you want to keep belongs in a volume ([Usecase 04](../04-volumes-and-networks/)) or in the image itself ([Usecase 02](../02-build-an-image/)).

## Gotchas

- `-p 80:8080` is the reverse of what you usually want. It is always `host:container`.
- `docker exec` only works on **running** containers. For a stopped or crashing one, start a new container from the same image with a shell: `docker run --rm -it nginx:stable-alpine sh`.
- `docker run` always creates a **new** container. To bring back a stopped one, use `docker start`.
- Re-running step 3 while `learn-docker-01` exists fails with a name conflict. Remove the old one first.
- Ctrl+C in step 1 stops the container because your terminal is attached to it. With `-d`, Ctrl+C on `docker logs -f` only stops following.
- Alpine-based images have `sh` (BusyBox), not `bash`.

## Try next

- Run a second copy on another port: `docker run -d --name learn-docker-01b -p 8081:80 nginx:stable-alpine`. Two containers, one image, separate writable layers.
- Watch resources live: `docker stats learn-docker-01`.

The next two also want port 8080, so run `docker rm -f learn-docker-01` first (or pick another host port):

- Serve your own folder with a bind mount: `docker run --rm -p 8080:80 -v "$PWD":/usr/share/nginx/html:ro nginx:stable-alpine`, then open <http://localhost:8080/README.md>. Edit the file on your host and reload: the change is visible immediately, because the container reads your folder directly.
- Try the echo server used across this repo: `docker run --rm -p 8080:80 traefik/whoami`, then `curl http://localhost:8080`.

## Clean up

```sh
docker rm -f learn-docker-01 learn-docker-01b 2>/dev/null
```

Optionally remove the image too. Other sections of this repo use `nginx:stable-alpine`, so keeping it saves a download later:

```sh
docker image rm nginx:stable-alpine
```
