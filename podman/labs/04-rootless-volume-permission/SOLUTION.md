# Solution — Lab 04

## Root cause

```
alice$ podman top writer user huser
USER        HUSER
1000        100999
alice$ podman unshare cat /proc/self/uid_map
         0       1000          1
         1     100000      65536
```

In a rootless container, IDs are **shifted**. Container uid 0 is alice (1000); container uid N ≥ 1 is box uid 100000 + N − 1. So container uid 1000 is box uid **100999**: a stranger to `~/data` (`drwxr-xr-x alice alice`). The same number inside and outside means nothing.

## Fix

```diff
 [Container]
 Image=docker.io/library/alpine:3.21
 ContainerName=writer
 User=1000
+UserNS=keep-id
 Volume=%h/data:/data
```

```sh
docker compose up -d --build
./verify.sh
```

On a running server, as alice: edit `~/.config/containers/systemd/writer.container`, `systemctl --user daemon-reload`, `systemctl --user restart writer`.

`keep-id` builds the namespace differently: alice's uid and gid map to the **same** numbers inside the container (1000 = 1000), and the subordinate IDs fill the rest. Files the program writes belong to alice on the box.

```
alice$ podman top writer user huser
USER        HUSER
1000        1000
alice$ ls -l ~/data/out.log
-rw-r--r-- 1 alice alice ... out.log
```

## Other fixes, and why not here

| Fix | Effect | Problem |
| --- | --- | --- |
| `podman unshare chown 1000:1000 ~/data` | `~/data` belongs to 100999; the container may write | alice no longer owns her directory, and `out.log` belongs to 100999: she needs `podman unshare` to delete it |
| `chmod 777 ~/data` | Everybody may write | Every user on the server too |
| Remove `User=1000` | Container root = alice, files belong to alice | The program runs as root in the container, against the requirement |
| `UserNS=keep-id:uid=1000,gid=1000` | Same as `keep-id`, with explicit target IDs | Useful when the image's user is not alice's uid, e.g. `uid=101` for nginx |

## Lesson

- **Rootless + non-root image user + bind mount** = shifted owners. Check with `podman top <c> user huser`.
- `UserNS=keep-id` (or `--userns=keep-id`) when the container must write files the user owns.
- `podman unshare` shows files as the container sees them, and fixes owners inside the namespace.
- Named volumes avoid most of this: Podman creates them with the right owner inside the namespace. Bind mounts of directories the user also uses outside the container are where it hurts.
