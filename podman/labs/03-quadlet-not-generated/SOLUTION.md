# Solution — Lab 03

## Root cause

Two problems, found one after the other.

**1. An unknown key.** Quadlet refuses the whole file:

```
# /usr/libexec/podman/quadlet -dryrun
quadlet-generator[...]: Loading source unit file /etc/containers/systemd/web.container
converting "web.container": unsupported key 'Port' in group 'Container' in /etc/containers/systemd/web.container
```

(The prefix of the lines varies.) Plain systemd only warns about unknown keys and goes on. Quadlet cannot know what `podman run` option an unknown key should become, so it skips the file and no `web.service` is written. systemd never hears of it: `Unit web.service not found.`

The generator logs to the kernel log (`/dev/kmsg`) when it runs at boot. On a normal server, `journalctl -b | grep quadlet` or `dmesg | grep quadlet` shows the line. In this container, `/dev/kmsg` is the host's, so the message lands in your host's kernel log, not in the box's journal. `-dryrun` always works.

**2. No `[Install]` section.** With `PublishPort=8080:80`, `systemctl daemon-reload` and `systemctl start web` work. But after `docker compose restart` it is not running again. `systemctl enable web` is not possible for generated units:

```
Failed to enable unit: Unit /run/systemd/generator/web.service is transient or generated.
```

Quadlet creates the boot link itself, from `[Install]` in the source file. With none, the service only starts by hand.

## Fix

```diff
 [Container]
 Image=docker.io/library/nginx:stable-alpine
 ContainerName=web
-Port=8080:80
+PublishPort=8080:80

 [Service]
 Restart=always
 TimeoutStartSec=300
+
+[Install]
+WantedBy=multi-user.target
```

```sh
docker compose up -d --build
./verify.sh
```

On a running server: edit `/etc/containers/systemd/web.container`, `systemctl daemon-reload`, `systemctl start web`.

## Lesson

- **`Unit X.service not found` with a Quadlet file present**: run `/usr/libexec/podman/quadlet -dryrun` (or `-dryrun -user` for rootless). Make it part of every deployment.
- Quadlet is **strict**, systemd is lenient. Key names come from `man podman-systemd.unit`, not from `podman run --help`: `PublishPort=`, `Volume=`, `Environment=`, `Exec=`, `Network=`.
- Start at boot = `[Install]` with `WantedBy=` in the Quadlet file. `systemctl enable` does not work on generated units.
- `systemd-analyze --generators=true verify web.service` checks the generated unit as systemd sees it.
