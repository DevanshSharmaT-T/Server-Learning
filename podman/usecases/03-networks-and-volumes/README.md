# 03 — Networks and Volumes

**Level:** 🟢 Beginner · **Time:** ~25 min

## Goal

Connect containers so they find each other by name, and keep data in volumes that outlive any container. Learn the one networking difference from Docker that trips everyone up: the **default network has no DNS**.

## Diagram

```
 ┌─ box ─────────────────────────────────────────────────────────────────┐
 │                                                                       │
 │  network "podman" (default, 10.88.0.0/16, no DNS)                     │
 │     old ── wget http://web ──X  "bad address"                         │
 │                                                                       │
 │  network "appnet" (created by you, DNS by aardvark-dns)               │
 │     client ── wget http://web ──> web (nginx)                         │
 │                                     │ /usr/share/nginx/html           │
 │                                     v                                 │
 │  volume "site" = /var/lib/containers/storage/volumes/site/_data       │
 └───────────────────────────────────────────────────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `Dockerfile` | Same base as every setup here ([Install](../../docs/01-install.md)) |
| `docker-compose.yml` | One service, `box` |
| `verify.sh` | Creates a network and a volume, checks DNS and data, removes them again |

## Run

```sh
docker compose up -d --build
docker compose exec box bash
```

All commands run as root inside the box. Rootless works the same way, with networks and volumes per user.

## Walkthrough

### The default network

```sh
podman network ls
podman network inspect podman
```

```json
     "name": "podman",
     "driver": "bridge",
     "network_interface": "podman0",
     "subnets": [ { "subnet": "10.88.0.0/16", "gateway": "10.88.0.1" } ],
     "dns_enabled": false,
```

Every container without `--network` lands here. It can reach the internet and the box, and published ports work. But names do not:

```sh
podman run -d --name web docker.io/library/nginx:stable-alpine
podman run --rm docker.io/library/alpine:3.21 wget -qO- http://web/
# wget: bad address 'web'
IP=$(podman inspect web --format '{{.NetworkSettings.IPAddress}}'); echo $IP     # 10.88.0.x
podman run --rm docker.io/library/alpine:3.21 wget -qO- http://$IP/ | head -4     # by IP it works
podman rm -f web
```

Docker behaves the same on its default `bridge` network; Podman keeps that for compatibility. **Always create a network** for containers that talk to each other.

### A network with DNS

```sh
podman network create appnet
podman network inspect appnet --format '{{.DNSEnabled}} {{range .Subnets}}{{.Subnet}}{{end}}'
# true 10.89.0.0/24
podman run -d --name web --network appnet docker.io/library/nginx:stable-alpine
podman run --rm --network appnet docker.io/library/alpine:3.21 wget -qO- http://web/ | head -4
podman run --rm --network appnet docker.io/library/alpine:3.21 cat /etc/resolv.conf
# nameserver 10.89.0.1
```

| Piece | Role |
| --- | --- |
| **netavark** | Creates the bridge (`podman1`), the veth pairs, the addresses and the firewall rules |
| **aardvark-dns** | A small DNS server on the bridge's gateway address. Answers container names (and `--network-alias` names) of that network, forwards everything else |
| **nftables** | NAT for outgoing traffic and published ports. On Debian, netavark uses nftables, not iptables |

```sh
pgrep -a aardvark-dns
ip -br addr | grep podman
nft list tables                       # table inet netavark
nft list table inet netavark | less
```

`aardvark-dns` starts with the first container on a DNS network and stops with the last.

### More names, more networks

```sh
podman run -d --name api --network appnet --network-alias backend docker.io/library/nginx:stable-alpine
podman run --rm --network appnet docker.io/library/alpine:3.21 wget -qO- http://backend/ | head -1
podman network connect podman api        # one container, two networks
podman inspect api --format '{{range $k, $v := .NetworkSettings.Networks}}{{$k}} {{end}}'
podman rm -f api
```

### Volumes

```sh
podman volume create site
podman volume inspect site --format '{{.Mountpoint}}'
# /var/lib/containers/storage/volumes/site/_data
podman run --rm -v site:/site docker.io/library/alpine:3.21 sh -c 'echo "<h1>from a volume</h1>" > /site/index.html'
cat /var/lib/containers/storage/volumes/site/_data/index.html
podman rm -f web
podman run -d --name web --network appnet -p 8080:80 -v site:/usr/share/nginx/html:ro docker.io/library/nginx:stable-alpine
curl -s http://127.0.0.1:8080/
```

The container is gone and new; the data stayed. `:ro` mounts it read-only for nginx.

| Kind | Syntax | Lives in | Use for |
| --- | --- | --- | --- |
| Named volume | `-v site:/path` | Podman's storage | Databases, app data. Podman manages it |
| Bind mount | `-v /srv/site:/path` | Anywhere on the host | Config files, code you edit on the host |
| tmpfs | `--tmpfs /path` | Memory | Caches, secrets that must not touch disk |

A named volume that does not exist yet is created by `podman run`. An empty named volume is first filled with what the image has at that path (like Docker); a bind mount always hides it.

```sh
podman volume ls
podman volume rm site          # fails while a container uses it
podman system df               # space used by images, containers, volumes
```

## Verify

```sh
./verify.sh
```

## Gotchas

- **`wget: bad address 'web'` / `Could not resolve host`** between containers: they are on the default network, or on different networks ([Lab 02](../../labs/02-no-dns-on-default-network/)).
- **`podman network create` subnets** start at 10.89.0.0/24 and count up. If that collides with your LAN or VPN, set `--subnet`, or `default_subnet_pools` in `containers.conf`.
- **`podman volume prune`** deletes every volume no container uses, including the stopped container you meant to start again tomorrow.
- **`:Z` / `:z`** on bind mounts relabel files for SELinux (Fedora, RHEL). On Debian there is no SELinux by default and the options do nothing; on RHEL a missing `:Z` causes `Permission denied`.

## Try next

- `podman run --rm --network none docker.io/library/alpine:3.21 ip addr`: only `lo`.
- `podman network create --internal private`: containers on it cannot reach the outside.
- `podman volume export site > site.tar`, `podman volume import`.

## Clean up

```sh
podman rm -f web; podman network rm appnet; podman volume rm site    # inside
docker compose down -v                                               # outside
```
