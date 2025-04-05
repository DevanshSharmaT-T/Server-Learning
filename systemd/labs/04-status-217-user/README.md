# Lab 04 — status=217/USER

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Scenario

A security review said "nothing may run as root", so someone added `User=reporter` and `Group=reporter` to `reporter.service`. Since then:

```
# systemctl status reporter
× reporter.service - Reporter, writes a report file
     Active: activating (auto-restart) (Result: exit-code) since ...
    Process: 40 ExecStart=/usr/local/bin/reporter.sh (code=exited, status=217/USER)
```

A teammate suggests removing the two lines again.

## Start

```sh
docker compose up -d --build
./verify.sh       # fails
docker compose exec box bash
```

## Your task

Make `./verify.sh` pass: `reporter.service` is active, does **not** run as root, and writes `/var/lib/reporter/report.log`.

Constraints:

1. Removing `User=` (running as root) is not a fix.
2. Fix the files here, then `docker compose up -d --build`.

## Useful commands

```sh
journalctl -u reporter -n 20 --no-pager
getent passwd reporter
getent group reporter
ls -ld /var/lib/reporter
```

## Hints

<details><summary>Hint 1</summary>

`217/USER` is set by systemd before the program starts. The journal has a line from systemd explaining which step failed. Does the user exist?

</details>

<details><summary>Hint 2</summary>

There are two clean fixes. Create a system user in the image (`useradd --system`), or let systemd invent one at every start. [Usecase 06](../../usecases/06-environment-and-credentials/) used the second.

</details>

<details><summary>Hint 3</summary>

Either add `RUN useradd --system --no-create-home --shell /usr/sbin/nologin reporter` to the `Dockerfile`, or replace `User=` and `Group=` in the unit with `DynamicUser=yes`. `StateDirectory=` already creates `/var/lib/reporter` with the right owner in both cases.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
