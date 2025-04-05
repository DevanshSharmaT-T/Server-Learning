# Core concepts

## Units

A unit is anything systemd manages. Its name ends with its type: `nginx.service`, `backup.timer`, `multi-user.target`. `systemctl` accepts a service without the suffix: `systemctl status nginx` means `nginx.service`.

## Where unit files live

| Directory | Who writes there | Priority |
| --- | --- | --- |
| `/etc/systemd/system/` | You, the administrator | Highest |
| `/run/systemd/system/` | Generated at runtime, gone after reboot | Middle |
| `/usr/lib/systemd/system/` (`/lib/...` on older Debian) | Packages (`apt`, `dnf`) | Lowest |

A file in `/etc` with the same name **replaces** the package's file completely. A **drop-in** directory `/etc/systemd/system/<unit>.d/*.conf` **adds to or changes** single settings and survives package upgrades ([usecase 03](../usecases/03-drop-in-overrides/)).

`systemctl cat nginx` shows the file systemd actually uses, plus all drop-ins, each with its path.

## Loaded, enabled, active

Three independent questions, all visible in `systemctl status`:

```
● hello.service - Hello, prints a line every 5 seconds
     Loaded: loaded (/etc/systemd/system/hello.service; enabled; preset: enabled)
     Active: active (running) since Sat 2025-03-29 10:15:02 UTC; 3min ago
   Main PID: 41 (hello.sh)
```

| Question | Command | Answers |
| --- | --- | --- |
| Does systemd know the unit? | `Loaded:` | `loaded`, `not-found`, `bad-setting`, `masked` |
| Will it start at boot? | `systemctl is-enabled` | `enabled`, `disabled`, `static`, `masked` |
| Is it running now? | `systemctl is-active` | `active`, `inactive`, `failed`, `activating` |

`start` / `stop` change "now". `enable` / `disable` change "at boot". `enable --now` does both.

- **enable** reads `[Install]` (for example `WantedBy=multi-user.target`) and creates a symlink: `/etc/systemd/system/multi-user.target.wants/hello.service`. That is all enabling is.
- **static**: the unit has no `[Install]` section; something else starts it (a timer, a socket, another unit).
- **masked**: linked to `/dev/null`; it cannot be started at all, not even by hand. `unmask` reverses it.

## The unit file cache and `daemon-reload`

systemd reads unit files once and keeps them in memory. After you create or edit a unit file, it still uses the old version until you run:

```sh
systemctl daemon-reload
```

`systemctl` warns you: `Warning: The unit file, source configuration file or drop-ins of hello.service changed on disk. Run 'systemctl daemon-reload' to reload units.` `daemon-reload` does not restart anything; run `systemctl restart hello` afterwards to apply the change to the running process.

## Targets and boot

A target groups units, like a checkpoint during boot:

```
sysinit.target ──> basic.target ──> multi-user.target ──> graphical.target
                                     (servers stop here)   (desktops)
```

`systemctl get-default` shows the target the system boots into. On servers it is `multi-user.target`, which is why services say `WantedBy=multi-user.target`.

## Dependencies vs ordering

Two separate ideas, a common source of confusion:

| Directive | Means |
| --- | --- |
| `Wants=b` | When I start, start `b` too. If `b` fails, I still start |
| `Requires=b` | Same, but if `b` fails or stops, so do I |
| `After=b` | If both start in the same transaction, start me after `b` |
| `Before=b` | The reverse |

`Wants=` without `After=` starts both **in parallel**. Almost always you want both: `Wants=network-online.target` + `After=network-online.target`.

## cgroups: how systemd tracks processes

Every service runs in its own **control group** (`/sys/fs/cgroup/system.slice/hello.service/`). Every process the service starts, including forks and grandchildren, stays in that cgroup. So systemd knows exactly which processes belong to a service, can stop all of them, can count their memory and CPU, and can set limits. `systemd-cgls` shows the tree, `systemd-cgtop` shows usage live.

## journald

Everything a service writes to stdout and stderr goes to the **journal**, tagged with the unit name, PID, priority and timestamp. No log files to configure, rotate or find:

```sh
journalctl -u hello            # all logs of one unit
journalctl -u hello -f         # follow
journalctl -u hello -b         # since the current boot
journalctl -p err -b           # every error since boot, all units
```

[Usecase 05](../usecases/05-journald/) goes further.

Next: [Usecase 01 — Your first service](../usecases/01-first-service/)
