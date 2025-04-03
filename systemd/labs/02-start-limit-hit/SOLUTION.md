# Solution — Lab 02

## Root cause

The journal, from the top:

```
worker.sh[45]: config not found: /etc/worker/worker.conf
systemd[1]: worker.service: Main process exited, code=exited, status=1/FAILURE
systemd[1]: worker.service: Failed with result 'exit-code'.
systemd[1]: worker.service: Scheduled restart job, restart counter is at 1.
... four more times, 100 ms apart ...
systemd[1]: worker.service: Start request repeated too quickly.
systemd[1]: worker.service: Failed with result 'start-limit-hit'.
systemd[1]: Failed to start worker.service - Worker, processes the orders queue.
```

1. **The real error**: the config file is at `/etc/worker.conf`, the script reads `/etc/worker/worker.conf`. Every start fails immediately.
2. **The crash loop**: `Restart=always` with the default `RestartSec=100ms` restarts it 5 times within half a second.
3. **The safety net**: the default start limit (`StartLimitBurst=5` within `StartLimitIntervalSec=10s`) stops the loop and puts the unit in `failed (Result: start-limit-hit)`. From then on, `systemctl start` and `restart` are refused until the interval passes or someone runs `reset-failed`. Restarting by hand made it worse: each attempt counted against the limit.

`Restart=` cannot fix a configuration error: the service fails the same way every time.

## Fix

```diff
 # Dockerfile
-COPY etc/worker.conf /etc/worker.conf
+COPY etc/worker.conf /etc/worker/worker.conf
```

```diff
 # units/worker.service
 [Service]
 Type=exec
 ExecStart=/usr/local/bin/worker.sh
 Restart=always
+RestartSec=2s
```

```sh
docker compose up -d --build
./verify.sh
```

On a running server:

```sh
mkdir -p /etc/worker && mv /etc/worker.conf /etc/worker/worker.conf
systemctl edit worker              # [Service] RestartSec=2s
systemctl reset-failed worker
systemctl start worker
```

With `RestartSec=2s` and the default limit (5 starts in 10 s), a crash loop is never cut off by the limit: at most about 4 starts fit in 10 s. That is a choice: the service keeps retrying every 2 s forever. To give up after a while, set a wider window in `[Unit]`, for example `StartLimitIntervalSec=5min` and `StartLimitBurst=10`.

## Lesson

- `start-limit-hit` and `Start request repeated too quickly` mean "it crashed several times in a row". The reason is **above** those lines in `journalctl -u <unit>`.
- `systemctl reset-failed <unit>` clears the failed state and the counter. Fix the cause first.
- Always set `RestartSec=` when you set `Restart=`. The 100 ms default turns every failure into an instant crash loop.
- Make the program validate its configuration and exit with a clear message, as `worker.sh` does. Better yet, check it before the start: `ExecStartPre=/usr/local/bin/worker --check-config`.
