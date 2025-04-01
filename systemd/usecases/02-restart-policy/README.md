# 02 — Restart Policy

**Level:** 🟢 Beginner · **Time:** ~20 min

## Goal

Let systemd restart a crashing service, with a pause between attempts and a limit, so a temporary problem heals by itself and a permanent problem does not turn into an endless crash loop.

## Diagram

```
 boot ─> start #1 ─ exit 1 ─┐
                            │ RestartSec=2s
          start #2 ─ exit 1 ┤
                            │ RestartSec=2s
          start #3 ─ running ...            NRestarts=2

 Limit: more than StartLimitBurst=5 starts within StartLimitIntervalSec=60
        ─> Failed with result 'start-limit-hit', no more restarts
```

## Files

| File | Purpose |
| --- | --- |
| `bin/flaky.sh` | Fails on its first 2 starts ("cannot reach the database"), then runs |
| `units/flaky.service` | `Restart=on-failure`, `RestartSec=2s`, start limit 5 in 60 s |
| `Dockerfile`, `docker-compose.yml` | Same base as usecase 01 |
| `verify.sh` | Checks `NRestarts=2`, active, the restart settings and journal lines |

## Run

```sh
docker compose up -d --build
docker compose exec box journalctl -u flaky -f
```

## Walkthrough

### The restart settings

```ini
[Unit]
StartLimitIntervalSec=60
StartLimitBurst=5

[Service]
ExecStart=/usr/local/bin/flaky.sh
StateDirectory=flaky
Restart=on-failure
RestartSec=2s
```

| Key | Effect |
| --- | --- |
| `Restart=on-failure` | Restart after a non-zero exit code, a signal (except clean ones like `SIGTERM`), a timeout or a watchdog failure. Not after exit 0, not after `systemctl stop` |
| `RestartSec=2s` | Wait 2 s before restarting. The default 100 ms hammers whatever is broken |
| `StartLimitIntervalSec=`, `StartLimitBurst=` | In **`[Unit]`**. More than 5 starts in 60 s: stop trying |
| `StateDirectory=flaky` | Creates `/var/lib/flaky` and sets `$STATE_DIRECTORY`. The script keeps its start counter there |

### What the journal shows

```sh
journalctl -u flaky -o short-precise
```

```
systemd[1]: Starting flaky.service - Flaky, fails on its first two starts...
flaky.sh[48]: start number 1
flaky.sh[48]: cannot reach the database, giving up
systemd[1]: flaky.service: Main process exited, code=exited, status=1/FAILURE
systemd[1]: flaky.service: Failed with result 'exit-code'.
systemd[1]: flaky.service: Scheduled restart job, restart counter is at 1.
...
flaky.sh[61]: start number 3
flaky.sh[61]: connected, running
```

Both stdout and stderr land in the journal. stderr lines are not marked differently in the default output.

```sh
systemctl show flaky -p NRestarts -p Result -p ExecMainStatus
```

### Which `Restart=` value?

| Value | Restarts after | Use for |
| --- | --- | --- |
| `no` (default) | Never | One-shot jobs; services you watch otherwise |
| `on-failure` | Non-zero exit, unclean signal, timeout, watchdog | **Most services** |
| `on-abnormal` | Signal, timeout, watchdog, but not exit codes | Programs that exit non-zero on purpose |
| `always` | Everything, including exit 0 | Programs that must never stop, like a log shipper |

`systemctl stop` never triggers a restart, whatever the value.

### Run into the limit

Make the service crash on every start:

```sh
systemctl stop flaky
echo -100 > /var/lib/flaky/starts       # 100 more failures before it would work
systemctl start flaky
journalctl -u flaky -f
```

After 5 starts within 60 s:

```
systemd[1]: flaky.service: Start request repeated too quickly.
systemd[1]: flaky.service: Failed with result 'start-limit-hit'.
systemd[1]: Failed to start flaky.service - Flaky, fails on its first two starts.
```

Now even `systemctl start flaky` is refused until the interval passes. Clear it:

```sh
echo 2 > /var/lib/flaky/starts
systemctl reset-failed flaky
systemctl start flaky
```

[Lab 02](../../labs/02-start-limit-hit/) is a broken service stuck in exactly this state.

### Restart on a real server: who restarts systemd?

Nobody needs to; PID 1 cannot crash without the kernel panicking. That is why systemd is a good supervisor: the watcher is the most stable process on the machine.

## Verify

```sh
./verify.sh
```

## Gotchas

- **The start limit belongs in `[Unit]`.** Older guides put `StartLimitInterval=` and `StartLimitBurst=` in `[Service]`; that spelling is kept only for compatibility. Without any setting the defaults apply: 5 starts in 10 s.
- **`RestartSec=` × `StartLimitBurst=` must fit**: with `RestartSec=30s`, 5 starts never happen within a 60 s window, so the limit never triggers. That may be what you want; know it.
- **`Restart=always` hides bugs.** A service that dies every hour looks fine in `systemctl status`. Watch `NRestarts`.
- **Exit 0 is success.** A program that "crashes" with exit 0 is not restarted by `on-failure`.

## Try next

- `RestartSteps=` and `RestartMaxDelaySec=` (systemd 254+) increase the delay after each attempt: exponential backoff.
- Make the script exit with 3 and add `RestartPreventExitStatus=3`: "configuration error, do not retry".
- `systemctl kill -s KILL flaky`: restarted? Then `systemctl kill -s TERM flaky`.

## Clean up

```sh
docker compose down
```
