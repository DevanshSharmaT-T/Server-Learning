# 07 — Sandboxing

**Level:** 🔴 Advanced · **Time:** ~40 min

## Goal

Limit what a service can do if it is compromised, using only unit file options: read-only system, no root, no network, no view of other processes. Measure the result with `systemd-analyze security` and compare the same program with and without a sandbox.

## Diagram

```
                         notes-plain            notes-hardened
 user                    root                   dynamic user (no capabilities)
 /etc, /usr              read-write             read-only   (ProtectSystem=strict)
 /root, /home            read-write             invisible   (ProtectHome=yes)
 /var/lib/notes-*        read-write             read-write  (StateDirectory=, the only exception)
 /proc                   everything             own processes only (ProtectProc=invisible)
 network                 host network           none        (PrivateNetwork=yes)
 system calls            all                    @system-service minus @privileged @resources
 exposure score          ~9.6 UNSAFE            ~2 OK
```

## Files

| File | Purpose |
| --- | --- |
| `bin/notes.sh` | Writes a note every 5 s to `$STATE_DIRECTORY`; at start, probes what it is allowed to do |
| `units/notes-plain.service` | Defaults only |
| `units/notes-hardened.service` | The same program, sandboxed |
| `Dockerfile`, `docker-compose.yml` | Same base as usecase 01 |
| `verify.sh` | Compares probe results and exposure scores |

## Run

```sh
docker compose up -d --build
docker compose exec box bash
```

```sh
journalctl -u notes-plain -o cat | grep probe
journalctl -u notes-hardened -o cat | grep probe
```

```
probe write /etc: allowed          probe write /etc: denied
probe write /root: allowed         probe write /root: denied
probe write /usr/local: allowed    probe write /usr/local: denied
probe read /etc/shadow: allowed    probe read /etc/shadow: denied
probe see PID 1: allowed           probe see PID 1: denied
```

Both still do their actual job: `cat /var/lib/notes-*/notes.txt`.

## Walkthrough

### Measure first

```sh
systemd-analyze security                     # every service, sorted by exposure
systemd-analyze security notes-plain.service
systemd-analyze security notes-hardened.service
```

The detailed view lists each check with ✗ or ✓, a short explanation and its weight, and ends with:

```
→ Overall exposure level for notes-plain.service: 9.6 UNSAFE 😨
```

Lower is better. The score measures **exposure**, not whether the service is vulnerable: a 9.6 with perfect code is fine; a 2.0 with a remote code execution bug limits the damage. The exact numbers depend on the systemd version.

### The options, grouped

**Identity**

| Option | Effect |
| --- | --- |
| `DynamicUser=yes` | Throwaway non-root user ([usecase 06](../06-environment-and-credentials/)) |
| `NoNewPrivileges=yes` | `setuid` binaries such as `sudo` cannot raise privileges |
| `CapabilityBoundingSet=` (empty) | No Linux capabilities, even if the process becomes root |

A service that must start as root (to bind port 80, for example) keeps exactly what it needs: `CapabilityBoundingSet=CAP_NET_BIND_SERVICE` and `AmbientCapabilities=CAP_NET_BIND_SERVICE` with `User=www`.

**File system**

| Option | Effect |
| --- | --- |
| `ProtectSystem=strict` | Whole file system read-only, except `/dev`, `/proc`, `/sys` (handled by other options) and the paths below |
| `StateDirectory=`, `CacheDirectory=`, `LogsDirectory=`, `RuntimeDirectory=` | Writable directories owned by the service user |
| `ReadWritePaths=/srv/data` | Other writable paths |
| `ProtectHome=yes` | `/home`, `/root`, `/run/user` empty and inaccessible |
| `PrivateTmp=yes` | Own `/tmp` and `/var/tmp`, gone after stop |
| `PrivateDevices=yes` | `/dev` with only `null`, `zero`, `random` and similar |

**Kernel and processes**

| Option | Effect |
| --- | --- |
| `ProtectKernelTunables=`, `ProtectKernelModules=`, `ProtectKernelLogs=` | No writes to `/proc/sys` or `/sys`, no module loading, no `dmesg` |
| `ProtectControlGroups=yes` | `/sys/fs/cgroup` read-only |
| `ProtectProc=invisible`, `ProcSubset=pid` | Only its own processes in `/proc`, no system information files |
| `ProtectClock=`, `ProtectHostname=` | Cannot change the clock or the hostname |

**Network**

| Option | Effect |
| --- | --- |
| `PrivateNetwork=yes` | Only a loopback interface. For services that need no network |
| `RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6` | Allowed socket types; here only `AF_UNIX` |
| `IPAddressAllow=`, `IPAddressDeny=` | Per-service firewall, for services that do need the network |

**System calls**

| Option | Effect |
| --- | --- |
| `SystemCallFilter=@system-service` | Allow-list of system calls typical services need |
| `SystemCallFilter=~@privileged @resources` | Then remove groups (`~` means deny) |
| `SystemCallArchitectures=native` | No 32-bit system call tricks on 64-bit systems |
| `MemoryDenyWriteExecute=yes` | No memory that is writable and executable. **Breaks JIT compilers**: Java, Node.js, some Python packages |
| `RestrictNamespaces=`, `RestrictRealtime=`, `RestrictSUIDSGID=`, `LockPersonality=` | Close further rarely needed features |

`systemd-analyze syscall-filter @system-service` lists the calls in a group.

### How to harden a real service

1. Start from the hardened unit here as a drop-in for your service.
2. `systemctl daemon-reload && systemctl restart <svc>`, then use the service for real: requests, reloads, log rotation, backups.
3. On failure, read the journal. Typical signs:

| Sign | Likely option |
| --- | --- |
| `Read-only file system` | Add a `ReadWritePaths=` or `StateDirectory=` |
| `Permission denied` on a file it should read | `ProtectHome=`, `DynamicUser=` ownership |
| Process killed with `SIGSYS` (`status=31/SYS`) | `SystemCallFilter=`; find the call in `journalctl -k` or with `strace` |
| Exits on start, no output, `status=226/NAMESPACE` | A path in `ReadWritePaths=` does not exist, or namespaces unavailable |
| JIT crash, `mprotect` errors | `MemoryDenyWriteExecute=yes` |

4. Remove options one at a time until it works; keep the rest. A service at 4 instead of 2 is still far better than 9.6.

Many packaged services (chrony, systemd's own daemons, newer nginx and PostgreSQL packages) already ship with such options; compare with `systemctl cat`.

## Verify

```sh
./verify.sh
```

Prints both scores and checks that the hardened one is below 4.0 and below the plain one.

## Gotchas

- **Sandboxing in this container** relies on `privileged: true`: systemd creates namespaces and mounts inside the container. In an unprivileged container many of these options fail with `226/NAMESPACE`. On a VM or a real server they all work.
- **`ProtectSystem=strict` without a writable directory** makes the program fail on its first write. Every write location must be listed.
- **`PrivateTmp=yes` separates `/tmp`** between services: two services exchanging files through `/tmp` stop seeing each other's files.
- **`DynamicUser=yes` and existing files**: data in `/var/lib/<x>` owned by an old fixed user is not readable. Use `StateDirectory=` and let systemd fix ownership.
- **The score is a guide, not a goal.** Turning on an option the service then works around (for example `ReadWritePaths=/`) improves nothing.

## Try next

- Run `systemd-analyze security notes-hardened.service` and turn one ✗ into ✓ (hint: `PrivateUsers=yes`, `IPAddressDeny=any`, `DevicePolicy=closed`).
- Add `ReadOnlyPaths=/var/lib/notes-hardened` in a drop-in and watch the service fail. Which error appears?
- Try options interactively, without a unit: `systemd-run -P --wait -p ProtectSystem=strict -p DynamicUser=yes touch /etc/x`.
- Harden `hello.service` from [usecase 01](../01-first-service/) and get it below 2.0.

## Clean up

```sh
docker compose down
```
