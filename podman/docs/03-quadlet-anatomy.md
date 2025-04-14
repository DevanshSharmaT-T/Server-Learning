# Quadlet anatomy

A Quadlet file is a systemd unit file with one extra section. The full reference is `man podman-systemd.unit` ([online](https://docs.podman.io/en/latest/markdown/podman-systemd.unit.5.html)); this page covers what the usecases use and what you need most often. Keys are as in Podman 5.4 (Debian 13); older versions lack some.

## Where the files go

| Directory | Units for |
| --- | --- |
| `/etc/containers/systemd/` | the system (rootful), by the administrator |
| `/usr/share/containers/systemd/` | the system, by packages |
| `/run/containers/systemd/` | the system, until reboot |
| `~/.config/containers/systemd/` | one user (rootless) |
| `/etc/containers/systemd/users/<uid>/` | one user, by the administrator |
| `/etc/containers/systemd/users/` | every user, by the administrator |

Subdirectories are searched too. After adding or changing a file: `systemctl daemon-reload` (or `systemctl --user daemon-reload`).

## File types

| File | Generated unit | Creates |
| --- | --- | --- |
| `web.container` | `web.service` | A container, as with `podman run` |
| `data.volume` | `data-volume.service` | A named volume `systemd-data` |
| `app.network` | `app-network.service` | A network `systemd-app` |
| `blog.pod` | `blog-pod.service` | A pod; containers join with `Pod=blog.pod` |
| `blog.kube` | `blog.service` | Everything in a Kubernetes YAML file, as with `podman kube play` |
| `nginx.image` | `nginx-image.service` | Pulls an image, so containers can refer to `nginx.image` |
| `app.build` | `app-build.service` | Builds an image from a Containerfile |

## A complete `.container` file

```ini
[Unit]
Description=Website
After=network-online.target

[Container]
Image=docker.io/library/nginx:stable-alpine
ContainerName=web
PublishPort=8080:80
Volume=site.volume:/usr/share/nginx/html:ro
Volume=/srv/web/nginx.conf:/etc/nginx/nginx.conf:ro
Network=app.network
Environment=TZ=UTC
EnvironmentFile=/etc/web/env
HealthCmd=wget -q -O /dev/null http://127.0.0.1/
HealthInterval=30s
AutoUpdate=registry
Label=team=web

[Service]
Restart=always
TimeoutStartSec=300

[Install]
WantedBy=multi-user.target
```

### `[Container]` keys

| Key | `podman run` option | Notes |
| --- | --- | --- |
| `Image=` | the image | Full name; or `name.image` / `name.build` for another Quadlet file |
| `ContainerName=` | `--name` | Default `systemd-%N`: `systemd-web` |
| `Exec=` | command and arguments after the image | Shell-like quoting, as in `ExecStart=` |
| `PublishPort=` | `-p` | One per line |
| `Volume=` | `-v` | `x.volume:` refers to the Quadlet volume; `%h` is the user's home |
| `Network=` | `--network` | `x.network` refers to the Quadlet network; also `host`, `none`, an existing network |
| `Pod=` | `--pod` | `x.pod` file |
| `Environment=`, `EnvironmentFile=` | `-e`, `--env-file` | |
| `User=`, `Group=` | `--user` | |
| `UserNS=` | `--userns` | `keep-id` for rootless bind mounts ([Lab 04](../labs/04-rootless-volume-permission/)) |
| `HealthCmd=`, `HealthInterval=`, ... | `--health-cmd`, ... | |
| `Notify=` | `--sdnotify` | Default: started when the container runs. `true`: the app sends `READY=1`. `healthy`: after the first passing health check |
| `AutoUpdate=` | label `io.containers.autoupdate` | `registry` or `local` ([usecase 07](../usecases/07-auto-update/)) |
| `Label=` | `--label` | |
| `PodmanArgs=` | anything else | Escape hatch for options without a key |

Unknown keys are an **error**: Quadlet skips the whole file, and the unit does not exist ([Lab 03](../labs/03-quadlet-not-generated/)). Plain systemd sections are more forgiving.

### What Quadlet adds to `[Service]`

| Setting | Why |
| --- | --- |
| `Type=notify`, `NotifyAccess=all` | systemd waits until conmon (or the app) reports the container started |
| `KillMode=mixed` | Stop signal to the main process, then everything left in the cgroup |
| `Delegate=yes`, `--cgroups=split` | conmon and the container in the service's cgroup |
| `--rm --replace --cidfile=%t/%N.cid` | A fresh container on every start; a leftover with the same name is replaced |
| `ExecStop=`/`ExecStopPost=` `podman rm ...` | Removes the container on stop |
| `Environment=PODMAN_SYSTEMD_UNIT=%n` | Lets `podman auto-update` find the unit |
| `SyslogIdentifier=%N` | Journal lines are tagged with the unit name |

Your own `[Service]` keys are copied in: `Restart=`, `TimeoutStartSec=`, `ExecStartPre=`, resource limits (`MemoryMax=`, `CPUQuota=`), and everything from the [systemd section](../../systemd/).

### `[Install]`

Generated units **cannot be enabled**: `systemctl enable` fails with `Unit ... is transient or generated`. Quadlet reads `[Install]` itself and creates the links:

| Manager | Start at boot with |
| --- | --- |
| system (`/etc/containers/systemd/`) | `WantedBy=multi-user.target` |
| user (`~/.config/containers/systemd/`) | `WantedBy=default.target`, **and** lingering for the user |

Without `[Install]` the service starts only by hand, or as a dependency of another unit.

## `.volume` and `.network`

```ini
# site.volume
[Volume]
Label=app=web
```

```ini
# app.network
[Network]
Subnet=10.90.0.0/24
Label=app=web
```

Referred to as `site.volume` and `app.network`, they become `systemd-site` and `systemd-app` in Podman, and the container's unit gets `Requires=` and `After=` on `site-volume.service` / `app-network.service`. `VolumeName=` / `NetworkName=` set other names. Without the suffix (`Network=app`), Quadlet means an existing network called `app` and adds no dependency.

## `.kube`

```ini
# blog.kube
[Kube]
Yaml=/etc/containers/systemd/blog.yaml
PublishPort=8080:80

[Install]
WantedBy=multi-user.target
```

Runs `podman kube play` on start and `podman kube down` on stop. A way to keep one YAML file for both Podman servers and Kubernetes.

## Check before you reload

```sh
/usr/libexec/podman/quadlet -dryrun                 # rootful: every generated unit, or the errors
/usr/libexec/podman/quadlet -dryrun -user           # rootless, run as the user
systemd-analyze --generators=true verify web.service
systemctl cat web                                   # after daemon-reload: the unit systemd uses
```

The generated files are in `/run/systemd/generator/` (system) and `$XDG_RUNTIME_DIR/systemd/generator/` (user).

## Specifiers

systemd specifiers work in Quadlet files: `%h` (home directory), `%N` (unit name without suffix), `%t` (runtime directory: `/run` or `$XDG_RUNTIME_DIR`), `%U` (uid). A literal `%` is `%%`.

Next: [Usecase 05 — Quadlet](../usecases/05-quadlet/)
