# 02 — Rootless Containers

**Level:** 🟡 Intermediate · **Time:** ~30 min

## Goal

Run containers as an ordinary user, `alice`, with no root and no daemon. Understand the user namespace that makes it work: who "root" in the container really is, why files on volumes get strange owners, and what an unprivileged user cannot do.

## Diagram

```
 IDs inside the container          IDs on the box (the "host")
 ───────────────────────          ───────────────────────────
 0 (root)            ───────────>  1000 (alice)
 1 ... 65536         ───────────>  100000 ... 165535   (from /etc/subuid)
   e.g. 101 (nginx)  ───────────>  100100

 alice ──> podman ──> conmon ──> crun ──> nginx
 (no root anywhere; storage in ~/.local/share/containers)
```

## Files

| File | Purpose |
| --- | --- |
| `Dockerfile` | Same base as every setup here; the base already creates `alice` with subordinate IDs and lingering ([Install](../../docs/01-install.md)). Adds `/home/alice/data`. |
| `docker-compose.yml` | One service, `box` |
| `verify.sh` | Checks ID mapping, a rootless web server, port limits, file owners |

## Run

```sh
docker compose up -d --build
docker compose exec -u alice box bash
```

You are `alice` now (check with `id`). Her `~/.bashrc` sets `XDG_RUNTIME_DIR=/run/user/1000`, which a real login sets for you; `docker compose exec` is not a login. A second shell as root: `docker compose exec box bash`.

## Walkthrough

### Rootless is the normal case

```sh
podman info --format '{{.Host.Security.Rootless}}'     # true
podman info --format '{{.Store.GraphRoot}}'            # /home/alice/.local/share/containers/storage
podman run --rm docker.io/library/alpine:3.21 id       # uid=0(root) gid=0(root)
```

`root` in the container. But not on the box.

### Subordinate IDs

```sh
grep alice /etc/subuid /etc/subgid
# /etc/subuid:alice:100000:65536
# /etc/subgid:alice:100000:65536
```

Root (the `Dockerfile`, or `useradd` on a normal install) gave alice 65536 extra user IDs starting at 100000. Podman builds a **user namespace** from them with the setuid helpers `newuidmap` / `newgidmap` (package `uidmap`):

```sh
podman unshare cat /proc/self/uid_map
#          0       1000          1
#          1     100000      65536
```

| Inside | On the box | Count |
| --- | --- | --- |
| 0 | 1000 (alice herself) | 1 |
| 1 | 100000 | 65536 |

So container uid N (N ≥ 1) is uid 100000 + N − 1 on the box. `podman unshare <cmd>` runs a command inside that namespace without a container; useful for fixing file owners (below).

### See it from outside

```sh
podman run -d --name web -p 8080:80 docker.io/library/nginx:stable-alpine
curl -s http://127.0.0.1:8080/ | head -4
```

In the root shell:

```sh
ps -eo user,uid,cmd | grep [n]ginx
# alice     1000 nginx: master process nginx -g daemon off;
# 100100  100100 nginx: worker process
```

The master runs as container root, that is alice. The workers run as the image's `nginx` user, uid 101, that is 100100. A process that breaks out of this container is alice, or a uid that owns nothing at all.

### What alice cannot do

```sh
podman run --rm -p 80:80 docker.io/library/nginx:stable-alpine
# Error: pasta failed with exit code 1:
# Failed to bind port 80 (Permission denied) for option '-t ...'     (wording varies by version)
```

Ports below `net.ipv4.ip_unprivileged_port_start` (1024 by default) need root. Options on a real server: a port ≥ 1024 behind a reverse proxy or firewall redirect, or lower the sysctl (`sysctl net.ipv4.ip_unprivileged_port_start=80`, as root, in `/etc/sysctl.d/`). Docker sets this sysctl to 0 inside its containers; `docker-compose.yml` sets it back to 1024 so the box behaves like a server.

Other limits: no `--privileged` access to the host's devices, cgroup limits only if systemd delegates them to the user, and `ping` only if `net.ipv4.ping_group_range` allows it.

### Networking: pasta

Rootless containers cannot create bridges or firewall rules on the host. Podman 5 uses **pasta** (package `passt`) instead: it copies the host's addresses into the container's network namespace and forwards traffic in user space.

```sh
podman run --rm docker.io/library/alpine:3.21 ip addr     # the box's own address, inside the container
pgrep -a pasta                                            # one per running rootless container with a network
```

### Volumes and file owners

```sh
podman run --rm -v ~/data:/data docker.io/library/alpine:3.21 touch /data/by-root
podman run --rm -v ~/data:/data --user 1000 docker.io/library/alpine:3.21 touch /data/by-1000
# touch: /data/by-1000: Permission denied
ls -ln ~/data
# -rw-r--r-- 1 1000 1000 ... by-root
```

Container root is alice, so it may write into her directory. Container uid 1000 is box uid 100999, which may not. The other direction:

```sh
podman run --rm -v ~/data:/data docker.io/library/alpine:3.21 sh -c 'mkdir /data/d && chown 1000:1000 /data/d'
ls -ln ~/data                 # d belongs to 100999
rm -r ~/data/d                # works here (alice owns ~/data) but not for files inside d
podman unshare ls -ln ~/data  # inside the namespace: 1000 again
podman unshare rm -r ~/data/d # always works
```

`--userns=keep-id` changes the mapping so alice is **also** uid 1000 inside the container. Images that run as a fixed non-root user and write to a bind mount usually need it ([Lab 04](../../labs/04-rootless-volume-permission/)):

```sh
podman run --rm --userns=keep-id -v ~/data:/data docker.io/library/alpine:3.21 sh -c 'id; touch /data/by-keep-id'
ls -ln ~/data                 # by-keep-id: 1000
```

### Separate worlds

```sh
podman images                 # alice's images
```

In the root shell, `podman images` and `podman ps` show root's, not alice's. Every user has their own storage under `~/.local/share/containers` and pulls images again.

## Verify

```sh
./verify.sh
```

## Gotchas

- **`there might not be enough IDs available in the namespace`**: the user has no (or too few) entries in `/etc/subuid` / `/etc/subgid`. Add them (`usermod --add-subuids 100000-165535 --add-subgids 100000-165535 alice`), then `podman system migrate`.
- **`sudo podman` or `su alice` without a login** mixes up environments. Rootless Podman needs `XDG_RUNTIME_DIR` (and a user session with D-Bus for the systemd cgroup manager). Log in as the user, or use `machinectl shell alice@`.
- **Home on NFS**: rootless storage on NFS often fails. Point `graphroot` in `~/.config/containers/storage.conf` to a local disk.
- **Different IDs on every machine**: `/etc/subuid` ranges are local. Files written by container uid 101 have different owners on different hosts.

## Try next

- `podman unshare cat /proc/self/gid_map`; then `podman run --rm --userns=keep-id docker.io/library/alpine:3.21 cat /proc/self/uid_map` and compare.
- `podman top web user huser` shows container user and host user side by side.
- As root: `sysctl -w net.ipv4.ip_unprivileged_port_start=80`, then try port 80 again as alice.

## Clean up

```sh
docker compose down -v
```
