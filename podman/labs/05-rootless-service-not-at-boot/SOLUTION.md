# Solution — Lab 05

## Root cause

```
# loginctl list-users
No users.                         (wording varies)
# systemctl status user@1000.service
○ user@1000.service - User Manager for UID 1000
     Active: inactive (dead)
# ls /var/lib/systemd/linger/
ls: cannot access '/var/lib/systemd/linger/': No such file or directory
```

`web.service` belongs to alice's **user manager**, `systemd --user`, which runs as `user@1000.service`. logind starts that manager when alice opens her **first session** (login, SSH, `su -`) and stops it after her **last session** ends, with every user service in it. `WantedBy=default.target` means "when the user manager starts", not "when the server boots".

**Lingering** changes that: logind starts the manager at boot and keeps it running without sessions. It is switched on per user with a file, `/var/lib/systemd/linger/<user>`. The base of every `Dockerfile` in this section creates it for alice; this lab's last line removes the whole directory again.

## Fix

```diff
 # Dockerfile
-# Clean image: no state from the build in /var/lib/systemd.
-RUN rm -rf /var/lib/systemd/linger
```

```sh
docker compose up -d --build
./verify.sh
```

On a real server, as root (or as alice herself, if polkit allows it):

```sh
loginctl enable-linger alice
loginctl show-user alice -p Linger        # Linger=yes
```

`enable-linger` also starts the manager immediately; no reboot needed. Inside a `Dockerfile`, no logind runs, so creating the file is the equivalent.

## Lesson

- **Rootless services on a server need lingering.** Without it they run only while the user is logged in.
- Symptoms: works after you log in to check, fails after reboot or logout. `loginctl show-user <user> -p Linger` and `ls /var/lib/systemd/linger/`.
- Lingering is the one step that needs root. Everything else in a rootless deployment (Quadlet files, `systemctl --user`, images) the user does alone.
- `KillUserProcesses=yes` in `/etc/systemd/logind.conf` also kills processes started by hand (`nohup`, `screen`) at logout. Lingering does not protect those; only services in the user manager survive.
