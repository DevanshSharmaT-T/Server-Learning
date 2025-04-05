# systemd

> The init system and service manager of almost every Linux server: starts, supervises, restarts and logs your services.

## What is it?

When Linux boots, the kernel starts exactly one process, **PID 1**. On Debian, Ubuntu, RHEL, Fedora, Arch and SUSE that process is **systemd**. It starts everything else, keeps it running, and stops it cleanly at shutdown.

Everything systemd manages is a **unit**, described by a small INI-style text file:

| Unit type | Example | What it is |
| --- | --- | --- |
| `.service` | `nginx.service` | A process to start and supervise |
| `.timer` | `logrotate.timer` | A schedule that starts a service (the modern cron) |
| `.socket` | `ssh.socket` | A listening socket that starts a service on the first connection |
| `.target` | `multi-user.target` | A group of units, a "state" of the system (like runlevels) |
| `.mount`, `.path`, `.slice`, ... | | File systems, file watches, resource groups |

Around the core there are companion tools that are part of the same project: **journald** (logs), `systemctl` (control), `journalctl` (read logs), `systemd-analyze` (boot time, unit checks, security scores), `systemd-tmpfiles`, `systemd-sysusers`, `systemd-resolved` and more.

This section uses `debian:13` with the distribution's systemd package.

## Why learn it?

- **Every service you deploy on a VM runs under it**: Nginx, PostgreSQL, Docker itself, your own app
- **Restarts and supervision for free**: `Restart=on-failure` instead of a hand-written watchdog ([usecase 02](usecases/02-restart-policy/))
- **Central logs** with filters by unit, priority and time ([usecase 05](usecases/05-journald/))
- **Timers** that log, survive downtime and never overlap ([usecase 04](usecases/04-timers/))
- **Sandboxing** without containers: read-only file system, no new privileges, dynamic users ([usecase 07](usecases/07-sandboxing/))
- "Why did the service not start?" is one of the most common questions in server work. The [labs](#labs) are exactly that.

## When NOT to use it

- **Inside application containers.** A container should run one process; Docker or Kubernetes is the supervisor. Running systemd inside a container (as this section does) is a **teaching setup**, not a pattern for production images.
- On Alpine (OpenRC), Void (runit), or minimal images without an init system.
- For per-user development processes on a laptop, a tool like PM2 or `supervisord` can be simpler. systemd does support **user units** (`systemctl --user`) too.

New to containers? Start with [docker/](../docker/).

## How this section runs systemd

systemd must be PID 1 and needs a writable cgroup tree. Every usecase and lab here starts a Debian container whose command is `/sbin/init`, with `privileged: true`. See [Install](docs/01-install.md) for why, the risks, and two alternatives (a VM, or your own Linux machine).

```sh
cd usecases/01-first-service
docker compose up -d --build
docker compose exec box systemctl status hello
docker compose exec box bash        # a shell "on the server"
```

`privileged: true` gives the container root-level access to your host. Use these setups only on a machine you control, and never expose them.

## 5-minute quick start

```sh
docker compose -f usecases/01-first-service/docker-compose.yml up -d --build
docker compose -f usecases/01-first-service/docker-compose.yml exec box bash
```

Inside:

```sh
systemctl is-system-running        # running (or degraded)
systemctl list-units --type=service
systemctl status hello
journalctl -u hello -f             # Ctrl+C to stop
systemctl stop hello && systemctl status hello
```

## Learning path

| Step | Read / run | Level |
| --- | --- | --- |
| 1 | [Install](docs/01-install.md) | 🟢 |
| 2 | [Core concepts](docs/02-core-concepts.md) | 🟢 |
| 3 | [Usecase 01 — Your first service](usecases/01-first-service/) | 🟢 |
| 4 | [Unit file anatomy](docs/03-unit-file-anatomy.md) | 🟢 |
| 5 | [Lab 01 — Unit not found](labs/01-unit-not-found/) | 🟢 |
| 6 | [Usecase 02 — Restart policy](usecases/02-restart-policy/) | 🟢 |
| 7 | [Lab 02 — Start request repeated too quickly](labs/02-start-limit-hit/) | 🟡 |
| 8 | [Usecase 03 — Drop-in overrides](usecases/03-drop-in-overrides/) | 🟡 |
| 9 | [Lab 03 — status=203/EXEC](labs/03-status-203-exec/) | 🟡 |
| 10 | [Usecase 04 — Timers](usecases/04-timers/) | 🟡 |
| 11 | [Lab 04 — status=217/USER](labs/04-status-217-user/) | 🟡 |
| 12 | [Operations](docs/04-operations.md) | 🟡 |
| 13 | [Usecase 05 — journald](usecases/05-journald/) | 🟡 |
| 14 | [Usecase 06 — Environment and credentials](usecases/06-environment-and-credentials/) | 🔴 |
| 15 | [Lab 05 — Timer never fires](labs/05-timer-never-fires/) | 🔴 |
| 16 | [Usecase 07 — Sandboxing](usecases/07-sandboxing/) | 🔴 |
| 17 | [Troubleshooting](docs/05-troubleshooting.md) | 🔴 |

## Usecases

| # | Usecase | Level |
| --- | --- | --- |
| 01 | [Your first service](usecases/01-first-service/) | 🟢 |
| 02 | [Restart policy](usecases/02-restart-policy/) | 🟢 |
| 03 | [Drop-in overrides](usecases/03-drop-in-overrides/) | 🟡 |
| 04 | [Timers](usecases/04-timers/) | 🟡 |
| 05 | [journald](usecases/05-journald/) | 🟡 |
| 06 | [Environment and credentials](usecases/06-environment-and-credentials/) | 🔴 |
| 07 | [Sandboxing](usecases/07-sandboxing/) | 🔴 |

Planned: socket activation, path units, resource limits with slices (`MemoryMax=`, `CPUQuota=`), user units and lingering, `systemd-tmpfiles`, templates (`app@.service`), dependencies and ordering between services.

## Labs

| # | Lab | Level |
| --- | --- | --- |
| 01 | [Unit not found](labs/01-unit-not-found/) | 🟢 |
| 02 | [Start request repeated too quickly](labs/02-start-limit-hit/) | 🟡 |
| 03 | [status=203/EXEC](labs/03-status-203-exec/) | 🟡 |
| 04 | [status=217/USER](labs/04-status-217-user/) | 🟡 |
| 05 | [Timer never fires](labs/05-timer-never-fires/) | 🔴 |

Nothing here publishes a port, so several setups can run side by side. Every image built in this section is named `learn-systemd/...`:

```sh
docker images --filter reference='learn-systemd/*'
docker image rm $(docker images -q --filter reference='learn-systemd/*')
```

See also: [cheatsheet](cheatsheet.md) · [resources](resources.md)
