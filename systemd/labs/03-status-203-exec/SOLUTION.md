# Solution — Lab 03

## Root cause

Two problems, the second one hidden by the first.

**1. Not executable.** `bin/run.sh` is mode 644 in the repository, and `COPY` keeps that mode:

```
# ls -l /opt/tool/run.sh
-rw-r--r-- 1 root root 190 ... /opt/tool/run.sh
# journalctl -u tool
(run.sh)[41]: tool.service: Unable to locate executable '/opt/tool/run.sh': Permission denied
(run.sh)[41]: tool.service: Failed at step EXEC spawning /opt/tool/run.sh: Permission denied
systemd[1]: tool.service: Main process exited, code=exited, status=203/EXEC
```

(Exact wording varies between systemd versions.)

**2. No shebang.** With the execute bit set, the error becomes:

```
(run.sh)[52]: tool.service: Failed to execute /opt/tool/run.sh: Exec format error
```

The first line of the script is a comment, not `#!/bin/sh`. The kernel looks at the first bytes of a file to decide how to run it: an ELF binary, or `#!` followed by an interpreter. Neither, so `ENOEXEC`, "Exec format error".

Why it worked on the laptop: `sh /opt/tool/run.sh` starts `sh`, which reads the file as **input**. That needs neither the execute bit nor a shebang. Running `./run.sh` from an interactive shell can also appear to work, because some shells retry a file that fails with `ENOEXEC` as a shell script. systemd calls `execve()` directly and has no such fallback.

## Fix

```diff
 # bin/run.sh
+#!/bin/sh
 # tool: checks disk usage every 15 seconds.
```

```diff
 # Dockerfile
-COPY bin/run.sh /opt/tool/run.sh
+COPY --chmod=755 bin/run.sh /opt/tool/run.sh
```

Also set the bit in Git, so other copies get it too: `chmod +x bin/run.sh` (Git records the execute bit).

```sh
docker compose up -d --build
./verify.sh
```

## Lesson

`203/EXEC` means "systemd could not start the binary". The program's own logs are empty; systemd's lines in `journalctl -u <unit>` say why:

| Message | Cause |
| --- | --- |
| `No such file or directory` | Wrong path, or for a script: the interpreter in the shebang does not exist (`#!/bin/bash` on Alpine, `\r` from Windows line endings in `#!/bin/sh\r`) |
| `Permission denied` | No execute bit, or the file system is mounted `noexec`, or `User=` cannot reach the directory |
| `Exec format error` | No shebang, or a binary for another CPU architecture (amd64 vs arm64) |

Test exactly what systemd does, without a shell in between: `systemd-run --wait -P /opt/tool/run.sh`.
