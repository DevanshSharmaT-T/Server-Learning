# 05 — Authentication and ACLs

**Level:** 🟡 Intermediate · **Time:** ~25 min

## Goal

Replace "one shared password" with **users**: disable anonymous access, give the application a user that can only touch its own keys and cannot run dangerous commands, and add a read-only user. All defined in an ACL file mounted into the container.

## Diagram

```
                        ┌─ redis ──────────────────────────────────────────────┐
 no AUTH ──────────────>│ default   off                       -> NOAUTH         │
 AUTH admin <pw> ──────>│ admin     ~*      +@all             -> everything     │
 AUTH app <pw> ────────>│ app       ~app:*  +@read +@write -@dangerous          │
 AUTH readonly <pw> ───>│ readonly  ~*      +@read -@dangerous                  │
                        └──────────────────────────────────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | Redis started with `--aclfile`, health check as `admin` |
| `users.acl` | One line per user. Lab-only plain-text passwords |
| `verify.sh` | Checks NOAUTH, WRONGPASS, and what each user may and may not do |

## Run

```sh
docker compose up -d
docker compose exec redis redis-cli PING
```

```
NOAUTH Authentication required.
```

Log in as the app user:

```sh
docker compose exec redis redis-cli --user app -a app-lab-only-pw --no-auth-warning
```

```
127.0.0.1:6379> ACL WHOAMI
"app"
127.0.0.1:6379> SET app:greeting hi
OK
127.0.0.1:6379> SET billing:secret x
(error) NOPERM No permissions to access a key
127.0.0.1:6379> FLUSHALL
(error) NOPERM User app has no permissions to run the 'flushall' command
```

Inside an interactive session you can also switch user with `AUTH admin admin-lab-only-pw`.

## Walkthrough

### The ACL file

```
user default off
user admin on >admin-lab-only-pw ~* &* +@all
user app on >app-lab-only-pw ~app:* &app:* +@read +@write -@dangerous +ping
user readonly on >readonly-lab-only-pw ~* -@all +@read -@dangerous +ping
```

Rules are applied **left to right**; later rules override earlier ones.

| Rule | Meaning |
| --- | --- |
| `on` / `off` | User enabled / disabled |
| `>password` | Add a password. `#<sha256-hex>` adds a hashed one instead |
| `nopass` | No password needed (how `default` works out of the box) |
| `~pattern` | Keys the user may access (`~*` = all). `%R~pattern` = read only, `%W~pattern` = write only |
| `&pattern` | Pub/Sub channels the user may use (none by default) |
| `+@category` / `-@category` | Allow / deny a whole command category |
| `+command` / `-command` | Allow / deny one command |
| `allkeys`, `allcommands`, `reset` | Shortcuts for `~*`, `+@all`, "start from nothing" |

Useful categories (list them all with `ACL CAT`, and the commands in one with `ACL CAT dangerous`):

| Category | Examples |
| --- | --- |
| `@read` | `GET`, `HGETALL`, `LRANGE`, `SCAN`, `KEYS` |
| `@write` | `SET`, `DEL`, `HSET`, `EXPIRE`, `FLUSHALL` |
| `@dangerous` | `FLUSHALL`, `FLUSHDB`, `KEYS`, `CONFIG`, `DEBUG`, `SHUTDOWN`, `ACL`, `MONITOR` |
| `@admin` | `CONFIG`, `BGSAVE`, `REPLICAOF`, `ACL` |
| `@keyspace`, `@string`, `@hash`, `@list`, `@set`, `@sortedset`, `@stream`, `@pubsub` | By data type / area |

So `+@read +@write -@dangerous` means "normal reads and writes, but not `FLUSHALL`, `KEYS`, `CONFIG` and friends", even though some of those are also in `@read` / `@write`.

The ACL file does **not** support comments. Keep explanations elsewhere (like this README).

### Disabling `default`

`default` is the user every connection starts as. Out of the box it is `on nopass ~* &* +@all`: anyone who can reach the port can do anything. Turning it `off` forces every client to `AUTH <user> <password>` first.

The older style, `requirepass <password>`, is just a shortcut for "give `default` this password". It is fine for a single app; ACL users are better as soon as several clients or people share one Redis.

### Connecting from code

```python
r = redis.Redis(host="redis", username="app", password=os.environ["REDIS_PASSWORD"])
```

Or as a URL: `redis://app:<password>@redis:6379/0`.

### Inspecting and changing users at runtime

```sh
A="docker compose exec redis redis-cli --user admin -a admin-lab-only-pw --no-auth-warning"
$A ACL LIST                          # every user with its rules
$A ACL GETUSER app                   # one user, structured
$A ACL DRYRUN app SET other:x 1      # "would app be allowed to...?"
$A ACL LOG                           # recent denied commands and failed logins
$A ACL SETUSER app '+get'            # change a user in memory
$A ACL LOAD                          # re-read users.acl, dropping runtime changes
```

`ACL LOG` is the first place to look when an app suddenly gets `NOPERM`: it shows which user, which command or key, and when.

### Hashed passwords

Plain passwords in `users.acl` are readable by anyone who can read the file. Store a SHA-256 hash instead:

```sh
printf '%s' 'app-lab-only-pw' | sha256sum
# user app on #<that-hex> ~app:* ...
```

`ACL LIST` always shows passwords hashed.

## Verify

```sh
./verify.sh
```

## Gotchas

- Authentication is not encryption. Passwords and data travel in clear text unless you enable TLS (`tls-port`, certificates). Keep Redis on a private network either way.
- Redis has no login delay or lockout: a published Redis with a weak password can be brute-forced fast. Use long random passwords, and still never publish the port.
- `aclfile` and `user ...` lines inside `redis.conf` are mutually exclusive: use one or the other.
- With `aclfile`, `CONFIG REWRITE` does not save users; `ACL SAVE` writes them to the ACL file. Here the file is mounted `:ro`, so `ACL SAVE` fails: the file in git stays the single source of truth.
- `-@dangerous` also removes `KEYS`. Code that uses `KEYS` breaks with `NOPERM`: good, switch it to `SCAN` ([Lab 05](../../labs/05-keys-freezes-app/)).
- Pub/Sub channels need explicit `&pattern` permissions (Redis 7+ default `acl-pubsub-default resetchannels`).
- Health checks and admin scripts also need credentials once `default` is off. `REDISCLI_AUTH=<password>` in the environment avoids putting the password on the command line (with `--user` for a named user).

## Try next

- Add a `metrics` user that may only run `INFO` and `PING`: `user metrics on >metrics-pw -@all +info +ping`. `docker compose restart redis` (or `ACL LOAD` as admin), then try `GET` with it.
- Give `app` read-only access to `config:*` keys: append `%R~config:*`. Check with `ACL DRYRUN app SET config:x 1`.
- Replace `app`'s password with its SHA-256 hash and confirm login still works.
- Run `ACL LOG` after verify.sh: you see every denied command it provoked.

## Clean up

```sh
docker compose down
```
