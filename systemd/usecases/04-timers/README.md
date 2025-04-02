# 04 — Timers

**Level:** 🟡 Intermediate · **Time:** ~25 min

## Goal

Replace a cron job with a systemd timer: a schedule in `backup.timer`, the job in `backup.service`. Read the schedule with `systemd-analyze calendar`, see past and next runs, and find each run's output in the journal.

## Diagram

```
 timers.target
   └─ backup.timer   OnCalendar=*:*:0/20   Persistent=true
        │ every 20 s
        v
      backup.service  Type=oneshot  (static: no [Install])
        ExecStart=/usr/local/bin/backup.sh ──> /var/backups/demo/etc-<time>.tar.gz
        stdout ──> journalctl -u backup.service
```

## Files

| File | Purpose |
| --- | --- |
| `units/backup.timer` | The schedule |
| `units/backup.service` | The job, `Type=oneshot` |
| `bin/backup.sh` | Archives `/etc`, keeps the newest 5 |
| `Dockerfile`, `docker-compose.yml` | Same base as usecase 01; enables the **timer** |
| `verify.sh` | Checks enabled/static, at least 2 runs, archives, last result |

## Run

```sh
docker compose up -d --build
docker compose exec box bash
```

## Walkthrough

### Two units

```ini
# backup.timer
[Timer]
OnCalendar=*:*:0/20
AccuracySec=1s
Persistent=true

[Install]
WantedBy=timers.target
```

```ini
# backup.service
[Service]
Type=oneshot
ExecStart=/usr/local/bin/backup.sh
```

- A timer starts the service with the **same name**. Another name: `Unit=other.service` in `[Timer]`.
- `Type=oneshot`: the service is "running" while the script runs, then `inactive (dead)` again. If the previous run is still busy when the timer fires, nothing new starts: runs **never overlap**.
- The **timer** is enabled; the service has no `[Install]` section and shows as `static`.

### When does it run?

```sh
systemctl list-timers
```

```
NEXT                        LEFT LAST                        PASSED UNIT         ACTIVATES
Sat 2025-04-01 10:00:20 UTC 12s  Sat 2025-04-01 10:00:00 UTC 7s ago backup.timer backup.service
```

Test any expression before using it:

```sh
systemd-analyze calendar '*:*:0/20' --iterations=3
systemd-analyze calendar 'Mon..Fri 09:00' 'daily' '*-*-01 03:30:00'
```

### OnCalendar syntax

Format: `DayOfWeek Year-Month-Day Hour:Minute:Second`. Any part can be `*`, a list (`1,15`), a range (`Mon..Fri`), or a repetition (`0/20`: from 0, every 20).

| Expression | Means | cron equivalent |
| --- | --- | --- |
| `hourly` | `*-*-* *:00:00` | `0 * * * *` |
| `daily` | `*-*-* 00:00:00` | `0 0 * * *` |
| `*-*-* 03:00:00` | Every day at 03:00 | `0 3 * * *` |
| `Mon..Fri 09:00` | Weekdays at 09:00 | `0 9 * * 1-5` |
| `*:0/15` | Every 15 minutes | `*/15 * * * *` |
| `*-*-01 04:00` | 1st of every month | `0 4 1 * *` |
| `*:*:0/20` | Every 20 **seconds** | Not possible with cron |

`*:0/15` and `*:*:0/15` look similar and are very different; [Lab 05](../../labs/05-timer-never-fires/) is about that.

### Relative timers

Instead of the clock, count from an event:

```ini
[Timer]
OnBootSec=5min            # 5 min after boot
OnUnitActiveSec=1h        # then 1 h after each start of the service
```

Useful for "every hour, but not all machines at the same moment".

### Options that cron does not have

| Option | Effect |
| --- | --- |
| `Persistent=true` | If the machine was off at the scheduled time, run once right after boot. Last run is stored in `/var/lib/systemd/timers/` |
| `RandomizedDelaySec=15min` | Add a random delay: 200 servers do not all hit the backup target at 03:00:00 |
| `AccuracySec=` | How precisely to fire. Default 1 min, so systemd can batch wakeups |
| `WakeSystem=true` | Wake a suspended machine (laptops) |

### Logs, run by hand, last result

```sh
journalctl -u backup.service -o cat -n 5     # each run's output
systemctl start backup.service               # run now, waits until it finishes
systemctl status backup.service              # Result of the last run
ls -lt /var/backups/demo/
```

### cron vs timers

| | cron | systemd timer |
| --- | --- | --- |
| Output | Mailed, or lost | Journal, per run, with exit status |
| Overlap | Two runs can overlap | Never: the service is still active |
| Missed runs | Lost (except anacron) | `Persistent=true` |
| Environment | cron's own minimal environment | Same as any unit: `Environment=`, `User=`, sandboxing |
| Resource limits | No | `MemoryMax=`, `CPUQuota=`, `Nice=` |
| One file | Yes | No: two units |

## Verify

```sh
./verify.sh
```

Waits up to about 50 s for two runs.

## Gotchas

- **Enabling the service instead of the timer** runs the job once at boot and never again ([Lab 05](../../labs/05-timer-never-fires/)).
- **Changing the timer needs `daemon-reload` and `systemctl restart backup.timer`** to recompute the next elapse time.
- **`journalctl -u backup.timer`** shows only timer events; the job's output is under `backup.service`.
- **Time zone**: `OnCalendar` uses the system's local time unless you append one: `*-*-* 03:00:00 Europe/Berlin`. Around daylight saving changes, a 02:30 job may run twice or not at all; prefer UTC on servers.
- **`Type=simple` for a script** makes the service count as finished immediately, so runs can overlap. Use `oneshot`.

## Try next

- Change the schedule to `OnCalendar=*:*:0/10`, `daemon-reload`, `systemctl restart backup.timer`, `systemctl list-timers`.
- `systemctl stop backup.timer`, wait a minute, `systemctl start backup.timer`: with `Persistent=true`, does it run at once?
- Add `RandomizedDelaySec=10s` and watch the times in `journalctl -u backup.service`.
- A transient timer without writing files: `systemd-run --on-calendar='*:*:0/30' --unit=ping /bin/echo ping`.

## Clean up

```sh
docker compose down
```
