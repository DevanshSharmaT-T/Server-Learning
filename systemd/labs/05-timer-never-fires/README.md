# Lab 05 — Timer Never Fires

**Level:** 🔴 Advanced · **Time:** ~25 min

## Scenario

Upload leftovers in `/var/tmp/uploads` should be removed every 30 seconds. A colleague replaced the old cron job with `cleanup.service` and `cleanup.timer`, checked that `cleanup.service` is enabled, saw `cleanup: removed 0 old files` in the journal after boot, and closed the ticket.

A day later the directory is full. The journal shows exactly one run: at boot.

## Start

```sh
docker compose up -d --build
./verify.sh       # fails, after waiting about a minute
docker compose exec box bash
```

## Your task

Make `./verify.sh` pass: `cleanup.timer` is enabled and active, its schedule is every 30 seconds, and `cleanup.service` runs repeatedly.

Fix the files here, then `docker compose up -d --build`.

## Useful commands

```sh
systemctl list-timers --all
systemctl status cleanup.timer cleanup.service
systemctl is-enabled cleanup.timer cleanup.service
systemd-analyze calendar '*:0/30' --iterations=4
journalctl -u cleanup.service -o short-iso
```

## Hints

<details><summary>Hint 1</summary>

`systemctl list-timers --all`: is `cleanup.timer` there, and does it have a `NEXT` time? Which of the two units did the `Dockerfile` enable?

</details>

<details><summary>Hint 2</summary>

Once the timer runs, check how often. `systemd-analyze calendar` prints the normalized form of an expression and its next elapse times. Is `*:0/30` every 30 seconds?

</details>

<details><summary>Hint 3</summary>

Enable `cleanup.timer` instead of `cleanup.service` in the `Dockerfile`, remove the `[Install]` section from the service, and use `OnCalendar=*:*:0/30`.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
