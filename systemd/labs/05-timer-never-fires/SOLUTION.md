# Solution — Lab 05

## Root cause

Two problems, each enough to break the schedule.

**1. The wrong unit is enabled.** The `Dockerfile` runs `systemctl enable cleanup.service`. Because the service has `[Install] WantedBy=multi-user.target`, that works and starts the job once at every boot. The **timer** was never enabled, so it never runs:

```
# systemctl is-enabled cleanup.timer cleanup.service
disabled
enabled
# systemctl list-timers --all
NEXT LEFT LAST PASSED UNIT ACTIVATES
...                                    (no cleanup.timer)
```

**2. The schedule is every 30 minutes, not seconds.** With only two fields, `*:0/30` is `hour:minute`:

```
# systemd-analyze calendar '*:0/30' --iterations=3
  Original form: *:0/30
Normalized form: *-*-* *:00/30:00
    Next elapse: ... 10:30:00 UTC
       Iter. #2: ... 11:00:00 UTC
       Iter. #3: ... 11:30:00 UTC
```

Even after fixing the first problem, the cleanup would run twice an hour. The comment in the timer said "every 30 seconds", which is how this survives code review.

## Fix

```diff
 # Dockerfile
-RUN systemctl enable cleanup.service
+RUN systemctl enable cleanup.timer
```

```diff
 # units/cleanup.timer
 [Timer]
 # every 30 seconds
-OnCalendar=*:0/30
+OnCalendar=*:*:0/30
```

```diff
 # units/cleanup.service: started only by the timer
 [Service]
 Type=oneshot
 ExecStart=/usr/local/bin/cleanup.sh
-
-[Install]
-WantedBy=multi-user.target
```

Removing `[Install]` from the service is not required for `verify.sh`, but it makes the service `static`, so nobody can enable the wrong unit again. Add `Persistent=true` to the timer if a run missed during downtime should happen at boot.

On a running server:

```sh
systemctl disable cleanup.service
# edit /etc/systemd/system/cleanup.timer
systemctl daemon-reload
systemctl enable --now cleanup.timer
systemctl list-timers cleanup.timer
```

```sh
docker compose up -d --build
./verify.sh
```

## Lesson

- **Enable the timer, not the service.** `systemctl list-timers` is the check: every timer you expect must be listed with a `NEXT` time.
- A service that a timer starts should have no `[Install]` section.
- **Always run `systemd-analyze calendar`** on a new expression. `*:0/30` means minutes, `*:*:0/30` means seconds.
- "It ran once after boot" does not mean the schedule works. Wait for the **second** run, or read `NEXT` in `list-timers`.
