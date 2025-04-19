# Lab 04 — Rootless Volume: Permission Denied

**Level:** 🔴 Advanced · **Time:** ~25 min

## Scenario

alice runs a small writer as a rootless Quadlet service. It appends a line to `~/data/out.log` every 5 seconds. Its program must not run as root, so the file says `User=1000`, which is alice's own uid. "Same uid as me, so it can write to my directory," she reasons. The service is active, but:

```
alice$ ls ~/data
alice$ journalctl --user -u writer        (or, as root: journalctl --user-unit writer)
sh: can't create /data/out.log: Permission denied
sh: can't create /data/out.log: Permission denied
```

## Start

```sh
docker compose up -d --build
./verify.sh       # fails
docker compose exec -u alice box bash
```

## Your task

Make `./verify.sh` pass: `~/data/out.log` grows, belongs to **alice** (so she can read, rotate and delete it without tricks), and the program in the container still runs as uid 1000.

Constraints:

1. Fix `quadlet/writer.container` (and the `Dockerfile` if needed), then `docker compose up -d --build` and `./verify.sh`.
2. `~/data` stays owned by alice with mode `755`. No `chmod 777`, no `User=0`.

## Useful commands

```sh
id
ls -ln ~/data ~
podman exec writer id
podman unshare cat /proc/self/uid_map
podman top writer user huser
systemctl --user status writer
systemctl --user daemon-reload && systemctl --user restart writer
```

## Hints

<details><summary>Hint 1</summary>

`podman top writer user huser` shows the user inside the container and the user on the box. Are they the same?

</details>

<details><summary>Hint 2</summary>

`podman unshare cat /proc/self/uid_map`: container uid 0 is alice. Container uid 1000 is box uid 100000 + 999.

</details>

<details><summary>Hint 3</summary>

A different user namespace mapping makes container uid 1000 equal to alice. The Quadlet key is `UserNS=`; the value is the same as for `podman run --userns`.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
