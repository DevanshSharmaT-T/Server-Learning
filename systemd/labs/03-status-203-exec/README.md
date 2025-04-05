# Lab 03 — status=203/EXEC

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Scenario

A small monitoring script was installed as `tool.service`. Its author tested it on their laptop with `sh /opt/tool/run.sh` and it worked. Under systemd it never runs:

```
# systemctl status tool
× tool.service - Tool, reports disk usage
     Active: activating (auto-restart) (Result: exit-code) since ...
    Process: 41 ExecStart=/opt/tool/run.sh (code=exited, status=203/EXEC)
```

The script itself never printed anything.

## Start

```sh
docker compose up -d --build
./verify.sh       # fails
docker compose exec box bash
```

## Your task

Make `./verify.sh` pass: `tool.service` is active and its output is in the journal.

Constraints:

1. Keep `ExecStart=/opt/tool/run.sh`. Do not work around it with `ExecStart=/bin/sh /opt/tool/run.sh`.
2. Fix the files here (`Dockerfile`, `bin/run.sh`), then `docker compose up -d --build`.

## Useful commands

```sh
journalctl -u tool -n 20 --no-pager
ls -l /opt/tool/run.sh
head -1 /opt/tool/run.sh
/opt/tool/run.sh                 # what happens when you run it directly?
```

## Hints

<details><summary>Hint 1</summary>

`203/EXEC` means systemd could not **execute** the file: the program never started, so it could not log anything. systemd itself logged the reason; look for lines from `systemd[1]` or `(run.sh)` in the journal.

</details>

<details><summary>Hint 2</summary>

`ls -l` shows the permissions. In the `Dockerfile`, the other usecases copy scripts with `COPY --chmod=755`.

</details>

<details><summary>Hint 3</summary>

After fixing the permissions, the error changes to `Exec format error`. The kernel needs the first line of a script to say which interpreter runs it.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
