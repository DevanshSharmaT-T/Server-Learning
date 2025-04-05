# Install

systemd is not something you install on a server: it **is** the server's init system. Debian, Ubuntu, RHEL and its rebuilds, Fedora, Arch and SUSE all boot with it. The question for this section is only where to practise.

## Option 1: a container with systemd as PID 1 (used here)

Every usecase and lab has a `Dockerfile` that starts the same way:

```Dockerfile
FROM debian:13

ENV container=docker
RUN apt-get update \
 && apt-get install -y --no-install-recommends systemd systemd-sysv dbus procps \
 && rm -rf /var/lib/apt/lists/*

# Units that need real hardware or a console: nothing to do in a container.
RUN systemctl mask \
      getty.target console-getty.service \
      systemd-udevd.service systemd-udevd-control.socket systemd-udevd-kernel.socket \
      systemd-firstboot.service systemd-remount-fs.service

STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
```

| Line | Why |
| --- | --- |
| `systemd-sysv` | Provides `/sbin/init` as a link to systemd |
| `dbus` | `systemctl` talks to systemd over D-Bus for some commands |
| `ENV container=docker` | Tells systemd it runs in a container, so it skips hardware setup |
| `systemctl mask ...` | Links those units to `/dev/null`: they can never start. They would only fail and make the system `degraded` |
| `STOPSIGNAL SIGRTMIN+3` | The signal systemd treats as "shut down cleanly". Docker sends `SIGTERM` by default, which systemd as PID 1 would ignore |
| `CMD ["/sbin/init"]` | systemd becomes PID 1 |

And every `docker-compose.yml`:

```yaml
services:
  box:
    build: .
    privileged: true          # lab only: systemd needs a writable cgroup tree
    cgroup: private
    tmpfs:
      - /run
      - /run/lock
      - /tmp
```

| Key | Why |
| --- | --- |
| `privileged: true` | systemd creates a cgroup per service under `/sys/fs/cgroup`. Docker mounts it read-only in normal containers |
| `cgroup: private` | The container gets its own cgroup namespace: systemd sees its own subtree, not the host's |
| `tmpfs` `/run`, `/run/lock`, `/tmp` | systemd expects these as in-memory file systems, empty at every boot |

### The risk

`privileged: true` removes almost all isolation: the container can see the host's devices and load kernel modules. A process that escapes systemd inside the container is effectively root on your machine. Here that is acceptable because:

- you run only the files in this repository, which you can read,
- nothing publishes a port,
- `docker compose down` removes it.

**Never** use this pattern for production images or on a shared machine. In production, systemd runs on the VM or bare-metal server itself.

### Requirements

- Docker with **cgroup v2** (the default on current Docker Desktop and on Linux distributions from about 2021 on). Check: `docker info | grep -i cgroup` shows `Cgroup Version: 2`.
- On Docker Desktop for macOS or Windows, the containers run inside Docker's Linux VM; that works the same way.
- Rootless Docker and Podman need extra settings for systemd containers; not covered here.

## Option 2: a virtual machine

The most realistic setup: a full Ubuntu or Debian VM, booted by its own kernel. Any of these work:

```sh
multipass launch --name systemd-lab 24.04 && multipass shell systemd-lab
vagrant init debian/bookworm64 && vagrant up && vagrant ssh
```

Copy a usecase's files into the VM (`units/` into `/etc/systemd/system/`, `bin/` into `/usr/local/bin/`), then follow the README from `systemctl daemon-reload` on. `verify.sh` will not work there; it drives Docker.

## Option 3: your own Linux machine

Your laptop already runs systemd. You can copy units into `/etc/systemd/system/` and try everything, but every mistake happens on your real system. If you do, prefix your unit names with `lab-` and remove them afterwards:

```sh
sudo systemctl disable --now lab-*.service lab-*.timer
sudo rm /etc/systemd/system/lab-*
sudo systemctl daemon-reload
```

## Check that systemd is running

```sh
docker compose exec box ps -p 1 -o comm=           # systemd
docker compose exec box systemctl is-system-running
```

| Answer | Meaning |
| --- | --- |
| `starting` | Still booting; wait a few seconds |
| `running` | Booted, nothing failed |
| `degraded` | Booted, but at least one unit failed: `systemctl --failed` |
| `offline` / `Failed to connect to bus` | systemd is not PID 1; check `privileged` and `CMD` |

Next: [Core concepts](02-core-concepts.md)
