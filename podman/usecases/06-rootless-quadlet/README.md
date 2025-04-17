# 06 — Rootless Quadlet and Lingering

**Level:** 🔴 Advanced · **Time:** ~40 min

## Goal

Run a service as `alice`, from a Quadlet file in her home directory, managed by **her own systemd user manager**: no root to deploy, start, stop or read its logs. Make it start at boot, before and without anyone logging in.

## Diagram

```
 PID 1: systemd (system manager)
  ├─ ... system services
  └─ user@1000.service ── started at boot because alice "lingers"
      └─ systemd --user (alice's user manager)
           │  generator: ~/.config/containers/systemd/web.container
           v
          web.service (user unit) ── podman ── conmon ── nginx (as alice)
                                                           :80 <── 127.0.0.1:8080
                                                           reads ~/site
```

## Files

| File | Purpose |
| --- | --- |
| `Dockerfile` | Same base as every setup here (`alice`, subordinate IDs, lingering), plus alice's files |
| `docker-compose.yml` | One service, `box` |
| `quadlet/web.container` | alice's website, copied to `/home/alice/.config/containers/systemd/` |
| `site/index.html` | The page, copied to `/home/alice/site/` |
| `verify.sh` | Checks lingering, the user unit, ownership, the page, the journal |

## Run

```sh
docker compose up -d --build
docker compose exec -u alice box bash
systemctl --user status web        # the first boot pulls nginx: activating for a while
```

## Walkthrough

### Where rootless Quadlet files live

| Directory | For |
| --- | --- |
| `~/.config/containers/systemd/` | One user, written by that user (used here) |
| `/etc/containers/systemd/users/<uid>/` | One user, written by root |
| `/etc/containers/systemd/users/` | Every user, written by root |

The file is the same format as in [usecase 05](../05-quadlet/), with two differences:

```ini
Volume=%h/site:/usr/share/nginx/html:ro    # %h: the user's home directory
...
[Install]
WantedBy=default.target                    # user managers have no multi-user.target
```

### alice's own systemd

```sh
systemctl --user status web
systemctl --user list-units --type=service
/usr/libexec/podman/quadlet -dryrun -user     # what the user generator makes
systemctl --user cat web                      # /run/user/1000/systemd/generator/web.service
podman ps
curl -s http://127.0.0.1:8080/
```

Everything without `sudo`. Change the page and the unit:

```sh
echo '<h1>changed by alice</h1>' > ~/site/index.html
curl -s http://127.0.0.1:8080/
sed -i 's/8080:80/8081:80/' ~/.config/containers/systemd/web.container
systemctl --user daemon-reload
systemctl --user restart web
curl -s http://127.0.0.1:8081/
```

### Logs

```sh
journalctl --user -u web
```

On many systems this shows nothing for an ordinary user, because journald writes per-user journal files only with persistent storage (`/var/log/journal`). As root, the system journal has everything, with the user unit as a field:

```sh
journalctl _SYSTEMD_USER_UNIT=web.service -n 20      # as root
journalctl --user-unit web -n 20                      # the same, shorter
```

To let alice read her logs herself: `usermod -aG systemd-journal alice` (then she reads all logs), or persistent journal storage.

### Lingering: why it runs at boot

A user manager normally starts at the user's **first login** and stops after the **last logout**, taking every user service with it. For a server account that never logs in, that means: never.

```sh
loginctl show-user alice -p Linger          # Linger=yes (as root)
ls /var/lib/systemd/linger/                 # alice
loginctl list-users
```

**Lingering** starts the user manager at boot and keeps it after logout. `loginctl enable-linger alice` creates the file `/var/lib/systemd/linger/alice`; the `Dockerfile` creates it directly, because `loginctl` needs a running systemd. Without it, see [Lab 05](../../labs/05-rootless-service-not-at-boot/).

```sh
systemctl status user@1000.service          # as root: the user manager is a system service
systemd-cgls -u user@1000.service           # alice's web.service, conmon and nginx inside it
```

### Rootful or rootless?

| | Rootful (`/etc/containers/systemd/`) | Rootless (`~/.config/containers/systemd/`) |
| --- | --- | --- |
| Deploy and manage | root | the user |
| Container root is | real root | the user (and subordinate IDs) |
| Ports below 1024 | yes | no (without a sysctl change) |
| Networking | bridge, netavark, nftables | pasta in user space; slower for heavy traffic |
| Starts at boot | always | only with lingering |
| Units | `systemctl`, `journalctl -u` | `systemctl --user`, `journalctl --user-unit` (as root) |

A common pattern: one Linux user per application, each with lingering and its own Quadlet files. A compromise of one app stays inside that user.

## Verify

```sh
./verify.sh
```

## Gotchas

- **`Failed to connect to bus: No such file or directory`** from `systemctl --user`: no user manager (no lingering, no login), or `XDG_RUNTIME_DIR` is not set because you used `su` or `sudo -u`. Use `machinectl shell alice@` or a real login. In this box, `docker compose exec -u alice` works because `~/.bashrc` sets it.
- **The service stops after logout**: lingering is off.
- **`WantedBy=multi-user.target`** in a user unit: that target does not exist for the user manager, so nothing starts at boot. Use `default.target`.
- **Port 80**: rootless cannot publish it; see [usecase 02](../02-rootless/).

## Try next

- As root: `loginctl disable-linger alice`, then `docker compose restart` and `curl 127.0.0.1:8080`. Then `loginctl enable-linger alice`.
- Put a copy of `web.container` as `/etc/containers/systemd/users/1000/web2.container` (as root, change port and name), then `systemctl --user daemon-reload` as alice.
- `systemctl --user show web -p ControlGroup` and compare with `systemd-cgls`.

## Clean up

```sh
docker compose down -v
```
