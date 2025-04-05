# systemd Cheatsheet

## This section's containers

```sh
docker compose up -d --build                     # build, boot systemd
docker compose exec box bash                     # shell "on the server"
docker compose exec box systemctl status <unit>  # one command
docker compose exec box journalctl -u <unit> -f
docker compose down                              # stop and remove
```

## Services

```sh
systemctl status <unit>
systemctl start | stop | restart | reload <unit>
systemctl reload-or-restart <unit>
systemctl enable --now <unit>            # at boot + now
systemctl disable --now <unit>
systemctl mask | unmask <unit>           # forbid / allow any start
systemctl is-active | is-enabled | is-failed <unit>
systemctl reset-failed [<unit>]          # clear failed state and start limit
systemctl kill -s <SIGNAL> <unit>
```

## Inspect

```sh
systemctl list-units --type=service [--all]
systemctl list-unit-files [--state=enabled]
systemctl --failed
systemctl list-timers --all
systemctl list-dependencies <unit>
systemctl cat <unit>                     # file + drop-ins
systemctl show <unit> -p MainPID -p NRestarts -p Result -p ExecMainStatus
systemd-cgls; systemd-cgtop
systemd-delta                            # all overrides on the system
```

## Edit

```sh
systemctl edit <unit>                    # drop-in override.conf, auto daemon-reload
systemctl edit --full <unit>             # full copy in /etc
systemctl revert <unit>                  # remove your overrides
systemctl daemon-reload                  # after editing files by hand
systemd-analyze verify <file>
```

## Logs

```sh
journalctl -u <unit> [-f] [-e] [-n 50] [--no-pager]
journalctl -u <unit> --since "10 min ago" [--until ...]
journalctl -u <unit> -p err              # err and more severe
journalctl -b [-1]                       # this / previous boot
journalctl -t <identifier>               # SyslogIdentifier
journalctl -g '<regex>'
journalctl -o cat | short-iso | json-pretty | verbose
journalctl -F _SYSTEMD_UNIT              # all values of a field
journalctl --disk-usage
journalctl --vacuum-size=100M | --vacuum-time=7d
```

## Analyze

```sh
systemctl is-system-running             # running | degraded | starting
systemd-analyze [blame | critical-chain]
systemd-analyze calendar '<expr>' --iterations=5
systemd-analyze timespan 90s
systemd-analyze security [<unit>]
systemd-analyze syscall-filter @system-service
```

## One-off commands as a transient unit

```sh
systemd-run --wait -P <cmd>                               # run as a service, show output
systemd-run -p DynamicUser=yes -p ProtectSystem=strict -P --wait <cmd>
systemd-run --on-calendar='*:0/5' --unit=my-job <cmd>     # transient timer
systemd-run --scope -p MemoryMax=500M <cmd>               # limit an interactive command
```

## Unit file skeleton

```ini
[Unit]
Description=...
Wants=network-online.target
After=network-online.target

[Service]
Type=exec                     # simple | exec | oneshot | forking | notify
User=app                      # or DynamicUser=yes
WorkingDirectory=/opt/app
EnvironmentFile=-/etc/default/app
ExecStart=/opt/app/bin/server
Restart=on-failure
RestartSec=5s
StateDirectory=app

[Install]
WantedBy=multi-user.target
```

## Timer skeleton

```ini
[Timer]
OnCalendar=*-*-* 03:00:00     # or OnBootSec= + OnUnitActiveSec=
Persistent=true
RandomizedDelaySec=10min

[Install]
WantedBy=timers.target
```

## Paths

| Path | What |
| --- | --- |
| `/etc/systemd/system/` | Your units and drop-ins (`<unit>.d/*.conf`) |
| `/usr/lib/systemd/system/` | Package units |
| `/run/systemd/system/` | Runtime / transient units |
| `/etc/systemd/system/*.wants/` | Enable symlinks |
| `/etc/systemd/journald.conf.d/` | journald settings |
| `/var/log/journal/` | Persistent journal |
| `/var/lib/<name>` | `StateDirectory=` |
| `/run/credentials/<unit>/` | `LoadCredential=` |

## Exit statuses set by systemd

| Status | Meaning |
| --- | --- |
| `200/CHDIR` | `WorkingDirectory=` |
| `203/EXEC` | Cannot execute `ExecStart=` |
| `209/STDOUT` | Output setup |
| `216/GROUP`, `217/USER` | User or group missing |
| `226/NAMESPACE` | Sandbox setup |
| `243/CREDENTIALS` | Credential source missing |
