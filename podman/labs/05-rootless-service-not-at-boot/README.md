# Lab 05 — Rootless Service Not Started at Boot

**Level:** 🔴 Advanced · **Time:** ~25 min

## Scenario

alice deployed her website as a rootless Quadlet service, the way [usecase 06](../../usecases/06-rootless-quadlet/) shows. She tested it: logged in, `systemctl --user start web`, the site answered. Next morning, after a reboot of the server:

```
$ curl http://server:8080/
curl: (7) Failed to connect to server port 8080: Connection refused
```

When she logs in to look, it comes back by itself. When she logs out, it is gone again.

## Start

```sh
docker compose up -d --build
./verify.sh       # fails
docker compose exec box bash         # as root
```

To reproduce "alice logs in" from the root shell: `su - alice` (a real PAM login, starts a session). Then `exit`, and check again a few seconds later.

## Your task

Make `./verify.sh` pass: right after the box starts, with **nobody logged in**, alice's `web.service` runs and the site answers on port 8080.

Constraints:

1. Fix the `Dockerfile`, then `docker compose up -d --build` and `./verify.sh`.
2. The service stays a rootless user service of alice: no copy in `/etc/containers/systemd/`, no `User=` in a system unit.

## Useful commands

```sh
loginctl list-users
loginctl list-sessions
loginctl show-user alice
systemctl status user@1000.service
ls -l /run/user/
ls -l /var/lib/systemd/linger/
su - alice -c 'systemctl --user status web'
```

## Hints

<details><summary>Hint 1</summary>

`web.service` is a unit of alice's **user manager** (`user@1000.service`). Is that manager running right after boot? When does systemd start it?

</details>

<details><summary>Hint 2</summary>

`loginctl show-user alice -p Linger` (while she is logged in; otherwise logind may not know her at all).

</details>

<details><summary>Hint 3</summary>

`loginctl enable-linger alice` creates `/var/lib/systemd/linger/alice`. Look at the last line of the `Dockerfile`.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
