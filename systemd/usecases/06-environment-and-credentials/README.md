# 06 — Environment and Credentials

**Level:** 🔴 Advanced · **Time:** ~30 min

## Goal

Give a service its settings through an `EnvironmentFile` and its password through `LoadCredential=`, so the secret is never an environment variable, never in `systemctl show`, never in the journal, and readable only by that one service.

## Diagram

```
 /etc/default/api           (644)  LISTEN_PORT=8000 ...  ──EnvironmentFile=──> process environment
 /etc/credstore/db-password (600 root)
          │ LoadCredential=db-password:/etc/credstore/db-password
          v
 /run/credentials/api.service/db-password   (read-only, only this service's user)
          │ $CREDENTIALS_DIRECTORY/db-password
          v
 api.sh, running as a dynamic user (not root)
```

## Files

| File | Purpose |
| --- | --- |
| `etc/api.env` | Settings, installed as `/etc/default/api` |
| `etc/db-password` | A fake secret, installed as `/etc/credstore/db-password`, mode 600 |
| `units/api.service` | `DynamicUser=yes`, `EnvironmentFile=`, `LoadCredential=` |
| `bin/api.sh` | Prints where its settings come from and the password's **length** |
| `Dockerfile`, `docker-compose.yml` | Same base as usecase 01 |
| `verify.sh` | Checks environment, non-root user, credential location, no leaks |

## Run

```sh
docker compose up -d --build
docker compose exec box journalctl -u api -o cat
```

```
running as api (uid 61234)
listen port 8000, log level info
connecting to db.internal as api, password loaded (29 chars)
credentials directory: /run/credentials/api.service
```

The uid is chosen by systemd and differs between runs.

## Walkthrough

### Settings: `Environment=` and `EnvironmentFile=`

```ini
EnvironmentFile=/etc/default/api
Environment=TZ=UTC
```

- `EnvironmentFile=` reads `KEY=value` lines; `#` starts a comment. It is **not** a shell script: no `export`, no `$(...)`, no variable expansion.
- `EnvironmentFile=-/etc/default/api` (with `-`): no error if the file is missing.
- Debian packages use `/etc/default/<name>`, Red Hat uses `/etc/sysconfig/<name>`.
- After editing the file: `systemctl restart api`. No `daemon-reload` needed: the file is read at every start.

What the process got:

```sh
pid=$(systemctl show -p MainPID --value api)
tr '\0' '\n' < /proc/$pid/environ
```

### Why a password must not be an environment variable

With `Environment=DB_PASSWORD=...` the password would be:

| Visible in | To |
| --- | --- |
| `systemctl show api -p Environment` | Every local user (no root needed) |
| The unit file in `/etc/systemd/system/` | Every local user (mode 644) |
| `/proc/<pid>/environ` | Root and the service user |
| Every child process the service starts | Inherited automatically |
| Crash reports, debug dumps, `env` in a support script | Whoever reads them |

An `EnvironmentFile` with mode 600 fixes the first two, not the others.

### Secrets: `LoadCredential=`

```ini
LoadCredential=db-password:/etc/credstore/db-password
```

At each start systemd:

1. reads `/etc/credstore/db-password` as **root** (the service itself could not: it is not root),
2. writes it to `/run/credentials/api.service/db-password`, on a non-swappable in-memory file system, readable only by the service's user,
3. sets `$CREDENTIALS_DIRECTORY=/run/credentials/api.service`,
4. removes the copy when the service stops.

The program reads a **file**. Many programs already support that: `POSTGRES_PASSWORD_FILE`-style options, `--password-file`, or a config file path.

```sh
ls -l /run/credentials/api.service/
systemctl show api | grep -i credential        # LoadCredential=db-password:/etc/credstore/db-password, no value
```

| Directive | Source |
| --- | --- |
| `LoadCredential=name:/path` | A file (or a directory, or an `AF_UNIX` socket) |
| `LoadCredential=name` | Searches `/etc/credstore/`, `/run/credstore/`, ... |
| `SetCredential=name:value` | Inline value in the unit. Only for non-secrets or tests |
| `LoadCredentialEncrypted=` | Encrypted with `systemd-creds encrypt`, bound to this machine's TPM2 chip and/or `/var/lib/systemd/credential.secret` |

`systemd-creds encrypt` lets you keep the encrypted credential next to the unit file, even in Git: only that machine can decrypt it. Needs systemd 250+.

### `DynamicUser=yes`

The service runs as a user that systemd invents at start (uid range 61184-65519) and forgets at stop. No `useradd`, no leftover files owned by an old uid. It implies several protections: `ProtectSystem=strict`, `ProtectHome=read-only`, `PrivateTmp=yes`, `RemoveIPC=yes`, `NoNewPrivileges=yes`. The service can write only in directories you give it, such as `StateDirectory=` ([usecase 07](../07-sandboxing/)).

## Verify

```sh
./verify.sh
```

## Gotchas

- **`EnvironmentFile` with quotes**: `DB_USER="api"` works (quotes are removed), `DB_USER=$USER` does not expand.
- **`$CREDENTIALS_DIRECTORY` only exists for the service.** `ExecStart=/bin/sh -c 'mytool --pass $(cat ...)'` puts the password back on the command line, which every user sees in `ps`. Pass the **path**.
- **Status `243/CREDENTIALS`**: the source file does not exist or is not readable by root.
- **Changing the secret** needs `systemctl restart api`; the copy is made at start.
- **Old systemd**: `LoadCredential=` needs systemd 247 or newer (Debian 11+, Ubuntu 22.04+, RHEL 9+).

## Try next

- Add `Environment=DB_PASSWORD=oops` in a drop-in, `daemon-reload`, then `systemctl show api -p Environment` as a non-root user: `useradd -m bob && su bob -c 'systemctl show api -p Environment'`.
- Encrypt the credential: `systemd-creds encrypt --name=db-password /etc/credstore/db-password /etc/credstore.encrypted/db-password`, switch to `LoadCredentialEncrypted=db-password:/etc/credstore.encrypted/db-password`, restart.
- `systemd-run -p LoadCredential=x:/etc/credstore/db-password -P --wait sh -c 'ls -l $CREDENTIALS_DIRECTORY'`.

## Clean up

```sh
docker compose down
```
