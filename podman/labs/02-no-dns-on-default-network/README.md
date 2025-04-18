# Lab 02 — No DNS on the Default Network

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Scenario

Two Quadlet services on one server: `api` (nginx) and `client`, which calls `http://api/` every 5 seconds. Both are active, both containers run. The client's log:

```
# journalctl -u client -n 3 -o cat
api unreachable
api unreachable
api unreachable
```

"It works on my laptop with Docker Compose," says the developer. "Compose containers find each other by service name."

## Start

```sh
docker compose up -d --build
./verify.sh       # fails
docker compose exec box bash
```

## Your task

Make `./verify.sh` pass: `client` reaches `http://api/` by name, and its log says `api ok`.

Constraints:

1. Fix the files in `quadlet/` (you may add files there), then `docker compose up -d --build` and `./verify.sh`.
2. Keep the container names `api` and `client`. Do not use IP addresses or `--add-host`.

## Useful commands

```sh
podman ps
podman exec client wget -qO- http://api/
podman exec client cat /etc/resolv.conf
podman inspect api --format '{{.NetworkSettings.IPAddress}}'
podman network ls
podman network inspect podman
/usr/libexec/podman/quadlet -dryrun
```

## Hints

<details><summary>Hint 1</summary>

`podman exec client wget -qO- http://api/` says `bad address 'api'`. By IP address it works. So the network is fine; name resolution is missing.

</details>

<details><summary>Hint 2</summary>

Neither `.container` file has a `Network=` line. Look at `"dns_enabled"` in `podman network inspect podman`.

</details>

<details><summary>Hint 3</summary>

Add a file `quadlet/app.network` with a `[Network]` section, and `Network=app.network` to both `.container` files.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
