# Operations

## Daily commands

```sh
systemctl status nginx                 # state, main PID, cgroup, last 10 log lines
systemctl start|stop|restart nginx
systemctl reload nginx                 # ExecReload=: re-read config, keep connections
systemctl reload-or-restart nginx      # reload if the unit supports it, else restart
systemctl enable --now nginx           # start now and at boot
systemctl disable --now nginx
systemctl is-active nginx; systemctl is-enabled nginx; systemctl is-failed nginx
```

`is-active`, `is-enabled` and `is-failed` print one word and set the exit code. Use them in scripts:

```sh
systemctl is-active --quiet nginx || echo "nginx is down"
```

## What is on this machine?

```sh
systemctl list-units --type=service              # loaded and active
systemctl list-units --type=service --all        # including inactive
systemctl list-unit-files --state=enabled        # what starts at boot
systemctl --failed                               # everything in state failed
systemctl list-timers --all                      # timers, last and next run
systemctl list-dependencies multi-user.target    # what a target pulls in
```

## Changing a unit

| Change | Command | Then |
| --- | --- | --- |
| Override one setting | `systemctl edit nginx` | Saved as a drop-in; `daemon-reload` is automatic. `systemctl restart nginx` |
| Replace the whole file | `systemctl edit --full nginx` | Copy in `/etc/systemd/system/`. `restart` |
| Edited a file by hand | `systemctl daemon-reload` | `restart` |
| Back to the package version | `systemctl revert nginx` | Removes all overrides in `/etc`. `restart` |

## Logs

```sh
journalctl -u nginx -e               # jump to the end
journalctl -u nginx -f               # follow
journalctl -u nginx --since "10 min ago"
journalctl -u nginx --since today -p warning
journalctl -u nginx -o cat           # message only, no prefix
journalctl -u nginx -o json-pretty   # every field
journalctl -b -1 -p err              # errors from the previous boot
journalctl --disk-usage
journalctl --vacuum-time=2weeks      # delete older archived journal files
```

## After a failure

```sh
systemctl status app                 # Main process exited, code=exited, status=1/FAILURE
journalctl -u app -n 50 --no-pager   # what it printed before dying
systemctl show app -p NRestarts -p Result -p ExecMainStatus
systemctl reset-failed app           # clear the failed state and the start-limit counter
```

## Boot performance

```sh
systemd-analyze                     # Startup finished in ... (kernel) + ... (userspace)
systemd-analyze blame               # slowest units
systemd-analyze critical-chain      # the chain that the boot waited for
```

In a container there is no kernel or firmware time; only the userspace part is shown.

## Resource usage and limits

```sh
systemd-cgtop                                  # live CPU, memory, I/O per unit
systemctl show app -p MemoryCurrent -p CPUUsageNSec -p TasksCurrent
systemctl set-property app MemoryMax=512M      # persistent drop-in in /etc/systemd/system.control/
systemctl set-property --runtime app CPUQuota=50%   # until reboot
```

## Shutting down cleanly

`systemctl stop` sends `KillSignal=` (default `SIGTERM`) to **all** processes in the unit's cgroup, waits `TimeoutStopSec=`, then sends `SIGKILL`. If a service always takes the full 90 s to stop, it ignores `SIGTERM`; fix the program or set `KillSignal=SIGINT` (or whatever it handles).

`KillMode=` decides who gets the signal:

| Value | Effect |
| --- | --- |
| `control-group` (default) | Every process in the cgroup |
| `mixed` | `SIGTERM` to the main process, `SIGKILL` to the rest after the timeout |
| `process` | Only the main process; children are left running. Rarely right |

Next: [Usecase 05 — journald](../usecases/05-journald/)
