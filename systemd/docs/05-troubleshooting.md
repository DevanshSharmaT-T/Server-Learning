# Troubleshooting

Start every investigation with the same two commands:

```sh
systemctl status <unit>
journalctl -u <unit> -n 50 --no-pager
```

`status` shows **which** step failed and the exit status; the journal usually shows **why**.

## Exit statuses that systemd sets

When systemd itself could not start the process, the status is a number above 200 with a name. The program never ran, so its own logs are empty; the reason is in the journal, from systemd.

| Status | Meaning | Usual cause |
| --- | --- | --- |
| `200/CHDIR` | Could not change into `WorkingDirectory=` | Directory missing or not accessible by `User=` |
| `203/EXEC` | Could not execute `ExecStart=` | Wrong path, no execute bit, missing shebang, wrong architecture ([Lab 03](../labs/03-status-203-exec/)) |
| `209/STDOUT` | Could not set up stdout | `StandardOutput=file:` path not writable |
| `217/USER` | Could not resolve `User=` / `Group=` | User does not exist ([Lab 04](../labs/04-status-217-user/)) |
| `226/NAMESPACE` | Could not set up the sandbox | A `ReadWritePaths=` path missing, or the kernel/container does not allow namespaces |
| `243/CREDENTIALS` | Could not load a `LoadCredential=` file | Source file missing |

The program's own exit codes appear as `status=1/FAILURE`, `status=2/INVALIDARGUMENT`, and so on. Signals appear as `code=killed, status=9/KILL` or `status=15/TERM`; `9/KILL` without anyone killing it often means the **OOM killer** (`journalctl -k | grep -i oom`, `systemctl show -p Result` says `oom-kill`).

## Message → cause

| Message | Cause | Fix |
| --- | --- | --- |
| `Unit foo.service not found.` | No such file in the search path, or the unit cache is stale | Check the file name and directory; `systemctl daemon-reload` ([Lab 01](../labs/01-unit-not-found/)) |
| `Warning: The unit file ... changed on disk. Run 'systemctl daemon-reload' to reload units.` | You edited a file systemd already loaded | `systemctl daemon-reload` |
| `Start request repeated too quickly.` + `Failed with result 'start-limit-hit'` | Crash loop: more than `StartLimitBurst=` starts within `StartLimitIntervalSec=` | Fix the crash, then `systemctl reset-failed` ([Lab 02](../labs/02-start-limit-hit/)) |
| `Failed to determine user credentials: No such process` | `User=` does not exist | Create the user or use `DynamicUser=yes` |
| `Unknown key name 'X' in section 'Service', ignoring.` | Typo, wrong section, or an option newer than this systemd | `systemd-analyze verify`; `systemctl --version` |
| `Job for foo.service failed because the control process exited with error code.` | `ExecStartPre=` or a `forking` start failed | `journalctl -u foo` |
| `Job for foo.service failed because a timeout was exceeded.` | Start took longer than `TimeoutStartSec=`; often a wrong `Type=` (`forking` or `notify` on a program that never signals) | Use the correct `Type=` |
| `The unit files have no installation config` | No `[Install]` section | Add `WantedBy=` or let a timer/socket start it |
| `Unit foo.service is masked.` | Linked to `/dev/null` | `systemctl unmask foo` |
| `Failed to connect to bus: No such file or directory` | systemd is not PID 1 (plain container, chroot, WSL without systemd) | Start the container with `/sbin/init`; enable systemd in WSL |
| `System has not been booted with systemd as init system (PID 1). Can't operate.` | Same | Same |

## The service works when started by hand, but not from systemd

The most common question. The environment under systemd is different from your shell:

| Your shell | Under systemd |
| --- | --- |
| Your user | `root`, or `User=` |
| Your `PATH`, from `.bashrc` / `.profile` | A minimal fixed `PATH`; `.bashrc` is never read |
| Your variables (`JAVA_HOME`, `NODE_ENV`, ...) | Only `Environment=` / `EnvironmentFile=` |
| Current directory | `/` unless `WorkingDirectory=` |
| A terminal | No terminal; stdin is `/dev/null` |
| Runs until you close the shell | Stopped with `SIGTERM` on `stop`, killed with everything in its cgroup |

Reproduce the systemd environment by hand:

```sh
systemd-run --unit=test --pty --same-dir -p User=app /opt/app/bin/server
```

`systemctl show app -p Environment -p User -p WorkingDirectory` shows what systemd will use.

## Boot is stuck or slow

```sh
systemctl list-jobs                  # what is waiting right now
systemd-analyze critical-chain
systemd-analyze blame | head
```

`network-online.target` waiting for a network interface that never comes up is a classic: up to 2 minutes with `systemd-networkd-wait-online`.

## Timers

| Symptom | Check |
| --- | --- |
| Never runs | `systemctl list-timers --all`: is the **timer** enabled and active? ([Lab 05](../labs/05-timer-never-fires/)) |
| Runs at an unexpected time | `systemd-analyze calendar '<expression>'` shows the next elapse times |
| Did not run while the machine was off | Add `Persistent=true` |
| Ran, but the job failed | `journalctl -u <the .service, not the .timer>` |
