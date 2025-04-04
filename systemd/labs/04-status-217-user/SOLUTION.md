# Solution — Lab 04

## Root cause

```
# journalctl -u reporter
(reporter.sh)[40]: reporter.service: Failed to determine user credentials: No such process
(reporter.sh)[40]: reporter.service: Failed at step USER spawning /usr/local/bin/reporter.sh: No such process
systemd[1]: reporter.service: Main process exited, code=exited, status=217/USER
```

The user `reporter` does not exist: `getent passwd reporter` prints nothing. Before starting the program, systemd looks up `User=` and `Group=`; the lookup fails, so the program never runs. "No such process" is the confusing text for `ESRCH`, which the lookup returns for "not found".

Removing `User=` would make it work and run as root: exactly what the review asked to stop.

## Fix, option A: a system user

```diff
 # Dockerfile
+RUN useradd --system --no-create-home --shell /usr/sbin/nologin reporter
 COPY --chmod=755 bin/reporter.sh /usr/local/bin/reporter.sh
```

`useradd --system` also creates the group `reporter`. On a real server this belongs in the package or in configuration management. systemd's own way is a `sysusers.d` file, which `systemd-sysusers` applies at boot and package installation:

```
# /usr/lib/sysusers.d/reporter.conf
u reporter - "Reporter service" - /usr/sbin/nologin
```

## Fix, option B: `DynamicUser=yes`

```diff
 # units/reporter.service
 ExecStart=/usr/local/bin/reporter.sh
-User=reporter
-Group=reporter
+DynamicUser=yes
 StateDirectory=reporter
```

systemd allocates a user named after the unit (`reporter`) at each start, and removes it at stop. With `StateDirectory=`, the data lives in `/var/lib/private/reporter`, with `/var/lib/reporter` as a symlink, and systemd fixes the owner when the uid changes.

Option B also adds a sandbox (read-only system, private `/tmp`, no privilege escalation). It suits services that only need their own directories. Choose A when other programs must access the files with a stable owner, or when the service needs a fixed uid (shared file systems, file permissions in backups).

```sh
docker compose up -d --build
./verify.sh
```

## Lesson

- `217/USER`: `User=` or `Group=` does not exist. `216/GROUP` is the same for a separate `Group=`. Check with `getent passwd <name>`.
- Create service users together with the service: in the package, with `sysusers.d`, or with `DynamicUser=yes`. Never "just run it as root".
- `StateDirectory=`, `LogsDirectory=`, `CacheDirectory=` create directories owned by the service user. No `chown` in an `ExecStartPre=` needed.
