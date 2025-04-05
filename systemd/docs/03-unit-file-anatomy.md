# Unit file anatomy

A service unit has three sections. Example:

```ini
[Unit]
Description=Orders API
Documentation=https://example.com/orders/runbook
Wants=network-online.target
After=network-online.target postgresql.service

[Service]
Type=exec
User=orders
Group=orders
WorkingDirectory=/opt/orders
EnvironmentFile=/etc/default/orders
ExecStartPre=/opt/orders/bin/check-config
ExecStart=/opt/orders/bin/server --port 8000
ExecReload=/bin/kill -HUP $MAINPID
Restart=on-failure
RestartSec=5s
TimeoutStopSec=30s

[Install]
WantedBy=multi-user.target
```

## `[Unit]`: what it is and how it relates to others

| Key | Meaning |
| --- | --- |
| `Description=` | Shown in `status` and in the journal: `Started Orders API.` |
| `Documentation=` | URLs or `man:` pages, shown in `status` |
| `Wants=`, `Requires=` | Dependencies ([Core concepts](02-core-concepts.md#dependencies-vs-ordering)) |
| `After=`, `Before=` | Ordering |
| `StartLimitIntervalSec=`, `StartLimitBurst=` | Restart rate limit ([usecase 02](../usecases/02-restart-policy/)). In `[Unit]`, not `[Service]` |
| `ConditionPathExists=` | Skip the start silently if the condition is false |

## `[Service]`: how to run it

### `Type=`: when does systemd consider the start finished?

| Type | Started when | Use for |
| --- | --- | --- |
| `simple` (default) | Immediately after `fork()` | Long-running processes that stay in the foreground |
| `exec` | After the binary was executed successfully | Same as `simple`, but a wrong path makes `systemctl start` fail instead of the service failing a moment later. Prefer it for new units |
| `forking` | The started process exits and leaves a child running | Old daemons that "go to the background". Needs `PIDFile=` |
| `oneshot` | The process **exits** successfully | Scripts: backups, migrations. Often with a timer |
| `notify` | The process sends `READY=1` with `sd_notify()` | Daemons that support it (PostgreSQL, nginx with a patch, many Go/Rust apps) |

Rule: if your program stays in the foreground, use `exec` (or `simple`). Do not daemonize it yourself.

### Commands

| Key | Notes |
| --- | --- |
| `ExecStart=` | The main command. **Absolute path** for the binary on older systemd versions; no shell, so no pipes, `&&` or redirections. For those: `ExecStart=/bin/sh -c '...'` |
| `ExecStartPre=`, `ExecStartPost=` | Run before/after. A `-` prefix (`ExecStartPre=-/usr/bin/foo`) ignores failure |
| `ExecReload=` | What `systemctl reload` runs. `$MAINPID` is the main process |
| `ExecStop=` | Optional. Without it systemd sends `SIGTERM`, waits `TimeoutStopSec=`, then `SIGKILL` |

`%` and `$` are special in unit files: `%n` is the unit name, `%i` the instance, `$VAR` / `${VAR}` expand environment variables. A literal `%` is written `%%`.

### Identity and environment

| Key | Meaning |
| --- | --- |
| `User=`, `Group=` | Run as this user. Without it: **root** |
| `DynamicUser=yes` | Allocate a temporary user for each run ([usecase 07](../usecases/07-sandboxing/)) |
| `WorkingDirectory=` | Default is `/` |
| `Environment=KEY=value` | One or more variables |
| `EnvironmentFile=/etc/default/x` | `KEY=value` lines. `-` prefix: optional file |
| `LoadCredential=name:/path` | A secret, readable only by the service ([usecase 06](../usecases/06-environment-and-credentials/)) |
| `StateDirectory=`, `RuntimeDirectory=`, `LogsDirectory=` | Create `/var/lib/<x>`, `/run/<x>`, `/var/log/<x>` owned by the service user |

### Restarts and timeouts

| Key | Default | Meaning |
| --- | --- | --- |
| `Restart=` | `no` | `on-failure` (non-zero exit, signal, timeout), `always`, `on-abnormal`, ... |
| `RestartSec=` | `100ms` | Wait before restarting |
| `TimeoutStartSec=` | `90s` | Give up if the start takes longer |
| `TimeoutStopSec=` | `90s` | `SIGKILL` after this |
| `SuccessExitStatus=` | `0` | Extra exit codes that count as success |

## `[Install]`: what `enable` does

| Key | Meaning |
| --- | --- |
| `WantedBy=multi-user.target` | `enable` links the unit into `multi-user.target.wants/`: start at boot |
| `Alias=` | Additional name |
| `Also=` | Enable these units too |

Without `[Install]` the unit is **static**: `systemctl enable` answers `The unit files have no installation config`, and the unit only starts when something else pulls it in.

## Timer units

```ini
# backup.timer: starts backup.service (same name, different suffix)
[Timer]
OnCalendar=*-*-* 03:00:00
RandomizedDelaySec=15min
Persistent=true

[Install]
WantedBy=timers.target
```

You **enable the timer**, not the service. [Usecase 04](../usecases/04-timers/) has the details.

## Check before you load

```sh
systemd-analyze verify /etc/systemd/system/orders.service
systemd-analyze calendar '*-*-* 03:00:00'
systemd-analyze security orders.service
```

`verify` reports unknown keys, missing binaries and bad values that systemd would otherwise only log as warnings.

Next: [Lab 01 — Unit not found](../labs/01-unit-not-found/)
