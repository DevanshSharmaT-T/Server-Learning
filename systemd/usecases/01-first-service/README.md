# 01 — Your First Service

**Level:** 🟢 Beginner · **Time:** ~20 min

## Goal

Turn a script into a service that systemd starts at boot, supervises and logs. Learn to read `systemctl status`, start and stop the service, and see what `enable` really does.

## Diagram

```
 ┌─ container box (debian:13) ──────────────────────────────────────────────┐
 │ PID 1: systemd                                                           │
 │  └─ multi-user.target                                                    │
 │      └─ wants: hello.service  (/etc/systemd/system/hello.service)        │
 │                 ExecStart=/usr/local/bin/hello.sh                        │
 │                 stdout ──> journald ──> journalctl -u hello              │
 └──────────────────────────────────────────────────────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `Dockerfile` | Debian with systemd as PID 1 ([Install](../../docs/01-install.md)); copies and enables the service |
| `docker-compose.yml` | One service, `box`: privileged, own cgroup namespace, tmpfs for `/run` and `/tmp` |
| `bin/hello.sh` | The "program": prints a line every 5 seconds |
| `units/hello.service` | The unit file |
| `verify.sh` | Checks loaded, enabled, active, journal output |

## Run

```sh
docker compose up -d --build
docker compose exec box bash
```

Every command below runs **inside** the container, as root. On a real server you would prefix them with `sudo`.

## Walkthrough

### The unit file

```ini
[Unit]
Description=Hello, prints a line every 5 seconds

[Service]
Type=exec
ExecStart=/usr/local/bin/hello.sh

[Install]
WantedBy=multi-user.target
```

- `Type=exec`: the program stays in the foreground; systemd considers it started once the binary was executed.
- `ExecStart=`: absolute path, no shell features.
- `WantedBy=multi-user.target`: when enabled, start it with the normal boot.

The script does not daemonize, write a PID file or open a log file. That is systemd's job.

### Status

```sh
systemctl status hello
```

```
● hello.service - Hello, prints a line every 5 seconds
     Loaded: loaded (/etc/systemd/system/hello.service; enabled; preset: enabled)
     Active: active (running) since ...; 1min ago
   Main PID: 52 (hello.sh)
      Tasks: 2 (limit: ...)
     Memory: ...
     CGroup: /system.slice/hello.service
             ├─52 /bin/sh /usr/local/bin/hello.sh
             └─71 sleep 5

... hello.sh[52]: hello from systemd, line 12
```

| Line | Tells you |
| --- | --- |
| `Loaded:` | Which file, enabled or not |
| `Active:` | Running since when |
| `Main PID:` | The process systemd watches |
| `CGroup:` | **All** processes of the service, including `sleep` |
| Last lines | The latest journal entries |

### Logs

```sh
journalctl -u hello              # everything
journalctl -u hello -f           # follow, Ctrl+C to stop
journalctl -u hello -n 5 -o cat  # last 5, message only
```

### Start, stop, restart

```sh
systemctl stop hello
systemctl status hello        # Active: inactive (dead)
systemctl start hello
systemctl restart hello       # line counter starts again at 1
```

`stop` sends `SIGTERM` to every process in the cgroup. Both `hello.sh` and its `sleep` are gone; check with `ps aux`.

### Enable is just a symlink

```sh
ls -l /etc/systemd/system/multi-user.target.wants/
systemctl disable hello       # Removed "/etc/systemd/system/multi-user.target.wants/hello.service".
systemctl is-enabled hello    # disabled
systemctl is-active hello     # still active: disable does not stop it
systemctl enable --now hello  # Created symlink ...
```

The `Dockerfile` runs `systemctl enable hello.service` at build time. No systemd is running during a build; `enable` only reads `[Install]` and creates the link.

### Kill it and see what happens

```sh
pkill -f hello.sh
systemctl status hello        # Active: failed (Result: signal) or inactive
```

Nothing brings it back. `Restart=` is off by default. [Usecase 02](../02-restart-policy/) fixes that.

### Edit the unit

```sh
sed -i 's/every 5 seconds/every few seconds/' /etc/systemd/system/hello.service
systemctl status hello        # Warning: The unit file ... changed on disk. Run 'systemctl daemon-reload' ...
systemctl daemon-reload
systemctl status hello        # new description
```

Edits inside the container are lost on `docker compose down`. For a permanent change, edit `units/hello.service` and run `docker compose up -d --build`.

## Verify

```sh
./verify.sh
```

## Gotchas

- **`System has not been booted with systemd as init system (PID 1). Can't operate.`**: you ran `systemctl` in a container without `/sbin/init` as its command (or with `docker run` without the settings from `docker-compose.yml`).
- **`systemctl` without root** asks for a password via polkit on a real system. Use `sudo`.
- **The service runs as root.** No `User=` means root. Fine for this demo, not for real programs ([Lab 04](../../labs/04-status-217-user/)).
- **`Type=forking` for a foreground program**: systemd waits for the program to exit, then times out after 90 s. Foreground programs are `exec` or `simple`.

## Try next

- `systemctl show hello` lists every property; try `-p MainPID -p ActiveEnterTimestamp`.
- `systemd-cgls` shows the cgroup tree of the whole system.
- Run `systemd-analyze verify /etc/systemd/system/hello.service`, add an unknown key `Foo=bar` under `[Service]`, and run it again.
- `systemctl mask hello`, then `systemctl start hello`. Then `unmask`.

## Clean up

```sh
docker compose down
```
