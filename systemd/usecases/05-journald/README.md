# 05 — journald

**Level:** 🟡 Intermediate · **Time:** ~25 min

## Goal

Find the log lines you need fast: filter by unit, priority, time and field. Make a service log with real priorities, keep the journal on disk across reboots, and cap its size.

## Diagram

```
 app.sh stdout: "<3>request 5 failed: ..."
      │
      v
 journald ── parses <3> ──> PRIORITY=3, MESSAGE="request 5 failed: ..."
      │                     _SYSTEMD_UNIT=app.service, SYSLOG_IDENTIFIER=app, _PID, ...
      v
 /var/log/journal/<machine-id>/*.journal   (Storage=persistent, max 200M)
      │
      v
 journalctl -u app -p err --since "5 min ago"
```

## Files

| File | Purpose |
| --- | --- |
| `bin/app.sh` | Logs info and debug lines, a warning every 3rd and an error every 5th request |
| `units/app.service` | `SyslogIdentifier=app` |
| `journald.conf.d/10-persistent.conf` | `Storage=persistent` and size limits |
| `Dockerfile`, `docker-compose.yml` | Same base as usecase 01 |
| `verify.sh` | Checks storage, priority filters, fields |

## Run

```sh
docker compose up -d --build
docker compose exec box bash
```

## Walkthrough

### Priorities

The journal uses the 8 syslog levels:

| Number | Name | `-p` |
| --- | --- | --- |
| 0 | emerg | `emerg` |
| 1 | alert | `alert` |
| 2 | crit | `crit` |
| 3 | err | `err` |
| 4 | warning | `warning` |
| 5 | notice | `notice` |
| 6 | info | `info` |
| 7 | debug | `debug` |

`-p err` means "err **and more severe**" (0-3). A range: `-p warning..err`.

A program running under systemd sets the level by starting a line with `<N>`. journald removes the prefix. Without a prefix, stdout lines are `info` (`SyslogLevel=` changes that).

```sh
journalctl -u app -p err
journalctl -u app -p warning..warning -o cat
journalctl -u app -p debug -n 5
```

In a terminal, errors show in red and warnings in yellow or bold.

### Filters

```sh
journalctl -u app --since "2 min ago"
journalctl -u app --since "2025-04-02 10:00" --until "2025-04-02 10:05"
journalctl -u app -b                     # since this boot
journalctl -t app                        # by SyslogIdentifier
journalctl _PID=52                       # by any field
journalctl -u app -u cron                # several units, interleaved by time
journalctl -u app -g 'failed|slow'       # regular expression on the message
journalctl -k                            # kernel messages (empty in a container)
```

### Output formats

```sh
journalctl -u app -n 3 -o short-iso      # ISO timestamps
journalctl -u app -n 3 -o cat            # message only
journalctl -u app -n 1 -o json-pretty    # every field
journalctl -u app -n 1 -o verbose
```

`json-pretty` shows what journald stores for one line: `MESSAGE`, `PRIORITY`, `SYSLOG_IDENTIFIER`, `_SYSTEMD_UNIT`, `_PID`, `_UID`, `_HOSTNAME`, `_BOOT_ID`, timestamps. Fields starting with `_` are added by journald and cannot be faked by the program.

`journalctl -F _SYSTEMD_UNIT` lists every value of a field.

### Storage

```ini
# /etc/systemd/journald.conf.d/10-persistent.conf
[Journal]
Storage=persistent
SystemMaxUse=200M
SystemKeepFree=1G
MaxRetentionSec=1month
```

| `Storage=` | Where | After reboot |
| --- | --- | --- |
| `volatile` | `/run/log/journal` (memory) | Gone |
| `persistent` | `/var/log/journal` | Kept |
| `auto` (default) | Persistent if `/var/log/journal` exists, else volatile | Depends |

Many distributions create `/var/log/journal` at installation, which makes `auto` persistent; minimal images often do not. Check with `ls -d /var/log/journal`, or set `Storage=` explicitly as here.

```sh
journalctl --disk-usage
journalctl --list-boots
ls /var/log/journal/*/
```

Without limits, journald uses up to 10% of the file system (capped at 4 GiB). After changing `journald.conf`: `systemctl restart systemd-journald`.

### Cleaning up

```sh
journalctl --vacuum-size=100M
journalctl --vacuum-time=7d
journalctl --rotate                      # close the active files so vacuum can remove them
```

### Rate limiting

journald drops messages from a service that logs too much: by default more than 10000 messages in 30 s. You then see `Suppressed N messages from app.service`. Raise it per service with `LogRateLimitIntervalSec=` and `LogRateLimitBurst=` in `[Service]`, or for all in `journald.conf` (`RateLimitIntervalSec=`, `RateLimitBurst=`).

### And rsyslog, files in `/var/log`?

Many servers also run rsyslog, which receives everything from journald and writes the classic `/var/log/syslog`. Not needed for journald to work. Log shippers (Promtail/Alloy, Fluent Bit, Vector) can read the journal directly.

## Verify

```sh
./verify.sh
```

## Gotchas

- **`-p err` includes crit, alert and emerg.** It is a threshold, not one level.
- **Your user sees nothing**: only root and members of the `systemd-journal` (or `adm`) group can read system logs. `usermod -aG systemd-journal <user>`.
- **Lines from a crashed service look cut off**: the program buffered stdout. Python: `PYTHONUNBUFFERED=1`; many languages flush only on a newline when attached to a terminal.
- **`journalctl` opens a pager.** Add `--no-pager` in scripts, or `-n` / `-e`.
- **Time filters use local time.** `--since "10:00"` means 10:00 in the system's time zone; `-o short-iso-precise` or `--utc` avoids confusion.

## Try next

- `journalctl -u app -f -p warning` while it runs.
- `docker compose restart box`, then `journalctl -u app --since "10 min ago"`: lines from before the restart are still there. (`--list-boots` is not useful here: a container shares the host kernel's boot ID.)
- Add `MaxLevelStore=info` to `10-persistent.conf` inside the container, `systemctl restart systemd-journald`: new debug lines are no longer stored.
- `logger -p user.err "hello from logger"`, then `journalctl -p err -n 1`.

## Clean up

```sh
docker compose down
```
