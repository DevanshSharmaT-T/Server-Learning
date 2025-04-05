# Lab 02 — Start Request Repeated Too Quickly

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Scenario

After a deployment, `worker.service` is down. Someone tried `systemctl restart worker` several times, and now systemd even refuses to try:

```
# systemctl status worker
× worker.service - Worker, processes the orders queue
     Active: failed (Result: start-limit-hit) since ...
```

The service has `Restart=always`, "so it should just come back", says the person on call.

## Start

```sh
docker compose up -d --build
./verify.sh       # fails
docker compose exec box bash
```

## Your task

Make `./verify.sh` pass: `worker.service` is active, starts on the first attempt (`NRestarts=0`) and loads `/etc/worker/worker.conf`.

Constraints:

1. Keep `Restart=` (it is right to restart a worker), but make sure a future crash loop does not hammer the system: `RestartSec=` of at least 1 s.
2. Do not change `bin/worker.sh`; the path it reads is the documented one.
3. Fix the files here, then `docker compose up -d --build`.

## Useful commands

```sh
systemctl status worker
journalctl -u worker -n 30 --no-pager
systemctl show worker -p NRestarts -p Result -p RestartUSec
systemctl reset-failed worker
ls -l /etc/worker/ /etc/worker.conf
```

## Hints

<details><summary>Hint 1</summary>

`start-limit-hit` is a consequence, not the cause. Scroll up in the journal: what did the service print before it exited the first time?

</details>

<details><summary>Hint 2</summary>

`systemctl show worker -p RestartUSec` shows the default: `100ms`. With the default limit of 5 starts in 10 s, how long does a broken service get before systemd gives up?

</details>

<details><summary>Hint 3</summary>

The `Dockerfile` copies the config to `/etc/worker.conf`, the script reads `/etc/worker/worker.conf`. Fix the `COPY`, add `RestartSec=2s` to the unit. Inside a running container, a failed unit also needs `systemctl reset-failed worker` before it can start again.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
