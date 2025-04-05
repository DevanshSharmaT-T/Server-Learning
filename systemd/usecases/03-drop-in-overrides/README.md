# 03 — Drop-in Overrides

**Level:** 🟡 Intermediate · **Time:** ~25 min

## Goal

Change a service that a package installed without touching the package's file: set variables and replace its command with **drop-ins**, which survive upgrades and show exactly what you changed.

## Diagram

```
 /usr/lib/systemd/system/greeter.service          (package, never edit)
   Environment=GREETING=Hello NAME=world INTERVAL=5
   ExecStart=/usr/local/bin/greeter.sh
                    +
 /etc/systemd/system/greeter.service.d/            (yours, applied in name order)
   10-name.conf   Environment=NAME=ops-team INTERVAL=2
   20-loud.conf   ExecStart=   (clear)
                  ExecStart=/usr/local/bin/greeter.sh --loud
                    =
 effective unit: "HELLO, OPS-TEAM" every 2 s
```

## Files

| File | Purpose |
| --- | --- |
| `vendor/greeter.service` | The packaged unit, installed to `/usr/lib/systemd/system/` |
| `overrides/10-name.conf`, `overrides/20-loud.conf` | Drop-ins, installed to `/etc/systemd/system/greeter.service.d/` |
| `bin/greeter.sh` | Prints `$GREETING, $NAME` every `$INTERVAL` seconds; `--loud` in capitals |
| `Dockerfile`, `docker-compose.yml` | Same base as usecase 01 |
| `verify.sh` | Checks paths, merged environment, a single `ExecStart`, the journal |

## Run

```sh
docker compose up -d --build
docker compose exec box bash
```

## Walkthrough

### Three ways to change a unit

| Way | Where | Survives package upgrade | You see what changed |
| --- | --- | --- | --- |
| Edit the package's file | `/usr/lib/systemd/system/` | No: overwritten | No |
| Full copy | `/etc/systemd/system/greeter.service` | Yes, but you also miss the package's fixes | Only with `diff` |
| **Drop-in** | `/etc/systemd/system/greeter.service.d/*.conf` | Yes, and package fixes still apply | Yes: only your lines |

### What systemd actually uses

```sh
systemctl cat greeter
```

```
# /usr/lib/systemd/system/greeter.service
...
# /etc/systemd/system/greeter.service.d/10-name.conf
[Service]
Environment=NAME=ops-team INTERVAL=2

# /etc/systemd/system/greeter.service.d/20-loud.conf
[Service]
ExecStart=
ExecStart=/usr/local/bin/greeter.sh --loud
```

`systemctl status greeter` lists them under `Drop-In:`. `systemd-delta` lists every override on the system.

### Merge rules

Drop-ins are read in **alphabetical** order (hence `10-`, `20-`), after the main file. Each setting then follows its own rule:

| Kind of setting | Example | A drop-in ... |
| --- | --- | --- |
| Single value | `Type=`, `User=`, `RestartSec=` | Replaces it |
| List | `ExecStart=`, `ExecStartPre=`, `After=`, `Wants=` | **Adds** to it. An empty assignment (`ExecStart=`) clears the list first |
| `Environment=` | | Adds variables; a later value for the same name wins |

Without the empty `ExecStart=`, the service would have two commands and refuse to load:

```
greeter.service: Service has more than one ExecStart= setting, which is only allowed for Type=oneshot services. Refusing.
```

Check the effective values:

```sh
systemctl show greeter -p Environment -p ExecStart
```

### `systemctl edit`: the normal way on a server

```sh
systemctl edit greeter
```

opens an editor on `/etc/systemd/system/greeter.service.d/override.conf`, showing the current unit as comments. Write between the marked lines, save, and systemd reloads automatically. Then:

```sh
systemctl restart greeter
```

Try it: set `Environment=GREETING=Good morning`, restart, `journalctl -u greeter -n 3 -o cat`.

| Command | Does |
| --- | --- |
| `systemctl edit greeter` | Drop-in `override.conf` |
| `systemctl edit greeter --drop-in=30-limits` | Drop-in with your file name |
| `systemctl edit --full greeter` | Full copy in `/etc/systemd/system/` |
| `systemctl revert greeter` | Delete all of your overrides, back to the package's version |

### Drop-ins for everything

The same mechanism works for:

- every unit type (`.timer.d/`, `.socket.d/`)
- all units of a type: `/etc/systemd/system/service.d/*.conf` applies to **every** service
- systemd's own config: `/etc/systemd/journald.conf.d/`, `/etc/systemd/system.conf.d/`

## Verify

```sh
./verify.sh
```

## Gotchas

- **The section header is required.** Without the `[Service]` line, systemd ignores the settings and logs `Assignment outside of section. Ignoring.`
- **The file must end in `.conf`** and the directory must be named exactly `<unit name>.d`.
- **`daemon-reload`** is needed after creating drop-ins by hand. `systemctl edit` does it for you; a restart is still your job.
- **Clearing applies to lists only.** `Type=` simply takes the last value; no empty line needed.
- **`systemctl edit` and `EDITOR`**: in a minimal container, set `SYSTEMD_EDITOR=nano` or install an editor first. Here, write drop-ins with `cat > ... <<EOF`, then `systemctl daemon-reload`.

## Try next

- Add `overrides/30-restart.conf` with `Restart=on-failure`, rebuild, `systemctl show greeter -p Restart`.
- Inside the container, write `[Service]` + `Environment=NAME=early` to `greeter.service.d/05-early.conf` and to `99-late.conf` with `NAME=late`, `daemon-reload`, `restart`. Which name is printed, and why?
- `systemd-delta --type=extended`.

## Clean up

```sh
docker compose down
```
