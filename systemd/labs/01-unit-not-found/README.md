# Lab 01 — Unit Not Found

**Level:** 🟢 Beginner · **Time:** ~15 min

## Scenario

A colleague wrote `report.service` and added it to the image. "It is in `/etc/systemd/system`, I checked," they say. But on the server:

```
# systemctl enable --now report
Failed to enable unit: Unit file report.service does not exist.
# systemctl start report
Failed to start report.service: Unit report.service not found.
```

The report must run at every boot, without anyone starting it by hand.

## Start

```sh
docker compose up -d --build
./verify.sh       # fails
docker compose exec box bash
```

## Your task

Make `./verify.sh` pass: `report.service` is loaded from `/etc/systemd/system/report.service`, **enabled**, and active right after the container starts.

Constraints:

1. Fix the files in this directory (`Dockerfile`, `units/`), then `docker compose up -d --build` and `./verify.sh`. Changes made only inside the container are lost on rebuild.
2. Do not move the unit to `/usr/lib/systemd/system`.

Exploring and testing fixes inside the container first is a good idea.

## Useful commands

```sh
ls -l /etc/systemd/system/
systemctl list-unit-files 'report*'
systemctl cat report
systemctl daemon-reload
systemctl enable report
systemd-analyze verify /etc/systemd/system/report.service
```

## Hints

<details><summary>Hint 1</summary>

List `/etc/systemd/system/` and read the file names letter by letter. systemd finds units only by their exact file name, and the suffix decides the unit type.

</details>

<details><summary>Hint 2</summary>

After renaming the file inside the container, `systemctl start report` works. Does `systemctl enable report` work too? Read its message.

</details>

<details><summary>Hint 3</summary>

Two fixes: the `COPY` destination in the `Dockerfile` must end in `.service`, and the unit needs an `[Install]` section with `WantedBy=multi-user.target`. Then enable it at build time: `RUN systemctl enable report.service`.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
