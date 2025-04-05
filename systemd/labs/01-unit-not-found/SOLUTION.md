# Solution — Lab 01

## Root cause

Two separate problems, found one after the other.

**1. The file name.** The `Dockerfile` copies the unit to `/etc/systemd/system/report.sevice` (`sevice`, not `service`). systemd looks up units by exact file name, and an unknown suffix is not a unit type, so the file is invisible:

```
# ls /etc/systemd/system/
multi-user.target.wants  report.sevice  ...
# systemctl list-unit-files 'report*'
0 unit files listed.
```

**2. No `[Install]` section.** After renaming the file, `systemctl start report` works, but:

```
# systemctl enable report
The unit files have no installation config (WantedBy=, RequiredBy=, UpheldBy=,
Also=, or Alias= settings in the [Install] section, and DefaultInstance= for
template units). This means they are not meant to be enabled or disabled using systemctl.
```

(The exact wording varies between systemd versions.) `enable` only creates the symlinks listed in `[Install]`; with none, there is nothing to do. The unit is **static**: it starts only when something else pulls it in. So the service would run until the next reboot, and then not again.

## Fix

```diff
 # units/report.service
 [Service]
 Type=exec
 ExecStart=/usr/local/bin/report.sh
+
+[Install]
+WantedBy=multi-user.target
```

```diff
 # Dockerfile
 COPY --chmod=755 bin/report.sh /usr/local/bin/report.sh
-COPY units/report.service /etc/systemd/system/report.sevice
+COPY units/report.service /etc/systemd/system/report.service
+RUN systemctl enable report.service
```

```sh
docker compose up -d --build
./verify.sh
```

On a running server the same fix is:

```sh
mv /etc/systemd/system/report.sevice /etc/systemd/system/report.service
# add [Install] to the file
systemctl daemon-reload
systemctl enable --now report
```

## About `daemon-reload`

systemd keeps loaded units in memory. When a unit it has not loaded yet is requested, it looks on disk, so a brand-new file is usually found without a reload. But a unit that systemd already knows (including as `not-found`) keeps its old state until `systemctl daemon-reload`. That is why "it is not found, even though the file is right there" often ends with `daemon-reload`. It is cheap and does not restart services; when in doubt, run it.

## Lesson

- `Unit X not found`: check the **exact** file name and directory first (`ls`, `systemctl list-unit-files`), then `daemon-reload`.
- `start` works but `enable` does not: the unit has no `[Install]` section. `start` is "now", `enable` is "at boot", and they are independent.
- `systemctl is-enabled report` answers `static` for units without `[Install]`. A service you want at boot must say `enabled`.
- `systemd-analyze verify <file>` before deploying catches many unit mistakes.
