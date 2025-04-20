# Troubleshooting

Start every investigation with the unit, then the container:

```sh
systemctl status web                     # or: systemctl --user status web
journalctl -u web -n 50 --no-pager
podman ps -a --filter name=web
podman logs --tail 50 web
```

A Quadlet service that does not exist at all is a generator problem: `/usr/libexec/podman/quadlet -dryrun`.

## Message → cause

| Message | Cause | Fix |
| --- | --- | --- |
| `Error: short-name "nginx" did not resolve to an alias and no unqualified-search registries are defined in "/etc/containers/registries.conf"` | Image name without registry, no alias for it | Full name: `docker.io/library/nginx` ([Lab 01](../labs/01-short-name/)) |
| `short-name resolution enforced but cannot prompt without a TTY` | Short name, several search registries, `short-name-mode = "enforcing"`, no terminal (systemd, CI) | Full name |
| `wget: bad address 'api'` / `Could not resolve host` between containers | Default network (no DNS), or different networks | Create a network; `Network=x.network` in both ([Lab 02](../labs/02-no-dns-on-default-network/)) |
| `Unit web.service not found.` with a Quadlet file present | Generator rejected the file, or no `daemon-reload` | `quadlet -dryrun`, then `daemon-reload` ([Lab 03](../labs/03-quadlet-not-generated/)) |
| `unsupported key 'X' in group 'Container' in ...` | Typo, or a key newer than this Podman | `man podman-systemd.unit`; `podman --version` |
| `Failed to enable unit: Unit ... is transient or generated.` | `systemctl enable` on a Quadlet unit | Add `[Install]` to the Quadlet file |
| `Permission denied` on a bind mount, rootless | Container uid ≠ file owner after the user-namespace shift | `UserNS=keep-id`, or `podman unshare chown` ([Lab 04](../labs/04-rootless-volume-permission/)) |
| Rootless service runs only while the user is logged in | No lingering | `loginctl enable-linger <user>` ([Lab 05](../labs/05-rootless-service-not-at-boot/)) |
| `Failed to connect to bus: No such file or directory` from `systemctl --user` | No user manager, or `XDG_RUNTIME_DIR` unset (`su`, `sudo -u`) | Real login or `machinectl shell user@`; lingering |
| `pasta failed with exit code 1: ... Failed to bind port 80 (Permission denied)` | Rootless, port below 1024 | Port ≥ 1024, or lower `net.ipv4.ip_unprivileged_port_start` |
| `cannot expose privileged port 80, you can add 'net.ipv4.ip_unprivileged_port_start=80' to /etc/sysctl.conf ...` | Same, through rootlessport (rootless with a bridge network) | Same |
| `there might not be enough IDs available in the namespace` | User has no or too few entries in `/etc/subuid` / `/etc/subgid` | `usermod --add-subuids ... --add-subgids ...`, then `podman system migrate` |
| `published or exposed ports must be defined when the pod is created` | `-p` on a container that joins a pod | `-p` on `podman pod create` ([usecase 04](../usecases/04-pods/)) |
| `bind: address already in use` | Another container or host process has the port; in a pod, two containers on one port | `ss -tlnp`; change a port |
| `the container name "web" is already in use` | A stopped container with that name exists | `podman rm web`, or `--replace` |
| `toomanyrequests: You have reached your pull rate limit` | Docker Hub rate limit | Wait, log in (`podman login docker.io`), or a mirror in `registries.conf` |
| Unit `activating` for a long time, then `timeout` | First pull of a big image exceeds `TimeoutStartSec=` (90 s) | `TimeoutStartSec=300`, or pull first / `.image` unit |
| `Error: crun: ... executable file not found in $PATH` / `status 127` | `Exec=` names a program the image does not have | `podman run --rm -it <image> sh` and look |

## The container works with `podman run`, not as a Quadlet service

| By hand | Under Quadlet |
| --- | --- |
| Your shell's environment | Only `Environment=` / `EnvironmentFile=` |
| `-it` terminal | No terminal: no prompts (short names!) |
| The container stays after exit | `--rm`: gone; data only in volumes |
| `docker`-style name you chose | `systemd-<unit>` unless `ContainerName=` |
| Default network | Default network too, unless `Network=` |

Compare the generated command: `systemctl cat web | grep ExecStart`, and run that line by hand.

## Rootless checklist

```sh
id; echo $XDG_RUNTIME_DIR                      # /run/user/<uid>
grep $USER /etc/subuid /etc/subgid
podman unshare cat /proc/self/uid_map
loginctl show-user $USER -p Linger
systemctl --user status
podman info --format '{{.Host.NetworkBackend}} {{.Host.CgroupManager}}'
```

`podman system reset` deletes **all** of the user's containers, images, volumes and networks and starts over. A last resort.

## Networking checklist

```sh
podman network ls
podman inspect <c> --format '{{json .NetworkSettings.Networks}}'
podman network inspect <net> --format '{{.DNSEnabled}}'
podman exec <c> cat /etc/resolv.conf
podman exec <c> wget -qO- http://<other>/      # or curl, nc, whatever the image has
pgrep -a aardvark-dns
nft list table inet netavark                    # rootful port forwards and NAT
```

## Storage checklist

```sh
podman info --format '{{.Store.GraphDriverName}} {{.Store.GraphRoot}}'
podman system df
df -h /var/lib/containers                       # or ~/.local/share/containers
podman system check                             # consistency check of the storage
```

Next: [Docker to Podman](06-docker-to-podman.md)
