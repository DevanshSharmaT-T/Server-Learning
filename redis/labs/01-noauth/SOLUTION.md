# Solution — Lab 01

## Root cause

The response body shows the error redis-py raised:

```
Redis error: AuthenticationError: Authentication required.
```

That is the client-side name for this server reply, which you see verbatim with `redis-cli`:

```sh
docker compose exec redis redis-cli PING
```

```
NOAUTH Authentication required.
```

Redis was started with `--requirepass lab-only-s3cret`. From then on, every connection must send `AUTH <password>` before any other command, or the command is rejected with `NOAUTH`.

The app builds its client with `password=os.environ.get("REDIS_PASSWORD")`. The `app` service has no `REDIS_PASSWORD` in its environment, so the password is `None` and redis-py never sends `AUTH`. The developer is right that the app did not change: the deployment did not give it the new secret.

## Fix

```diff
 # docker-compose.yml
   app:
     environment:
       REDIS_HOST: redis
+      REDIS_PASSWORD: lab-only-s3cret
```

```sh
docker compose up -d
curl http://localhost:8080          # Visits: 1
./verify.sh
```

`up -d` sees the changed environment and recreates only the `app` container.

### Better: one place for the secret

The password is now written twice in the file. In a real project put it in `.env` (git-ignored) and reference it from both services:

```yaml
redis:
  command: ["redis-server", "--requirepass", "${REDIS_PASSWORD:?set it in .env}"]
app:
  environment:
    REDIS_PASSWORD: "${REDIS_PASSWORD:?set it in .env}"
```

Docker's [full-stack usecase](../../../docker/usecases/05-compose-full-stack/) shows this pattern. For stronger protection use Compose `secrets:` (files) or a secrets manager.

## Lesson

- `NOAUTH Authentication required.` = the client sent **no** credentials. `WRONGPASS invalid username-password pair or user is disabled.` = it sent **wrong** ones. Different bugs, different fixes.
- Adding or changing a password on the server is a change to every client too. Plan the rollout. ACL users can have several passwords at once (`ACL SETUSER app >old >new`), which lets you rotate without downtime: add the new one, update clients, remove the old one (`<old`).
- Never "fix" this by removing the password. A Redis without a password, reachable from a network, can be read, wiped, or used to write files on the host (`CONFIG SET dir` + `SAVE`).
