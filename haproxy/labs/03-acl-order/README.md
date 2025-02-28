# Lab 03 — ACL Order

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Scenario

One HAProxy fronts three apps: the public website, the public API, and an internal admin app. The admin app must receive both the admin API under `/api/admin/` and everything on the `admin.localhost` host name.

Since the config went live:

- Calls to `/api/admin/...` are answered by the **public API**, which returns 404 for them.
- Opening `http://admin.localhost:8080` shows the **public website**.

The rules "look right" to everyone who reviewed them.

The backends here are `whoami`, which always answers 200 and prints its own name. Read `Hostname:` as "which app the request reached".

## Start

```sh
docker compose up -d
curl -sI http://localhost:8080/api/admin/users | grep -i x-backend
curl -s -H 'Host: admin.localhost:8080' http://localhost:8080/ | grep Hostname
./verify.sh       # fails
```

## Your task

Make `./verify.sh` pass. Change only `haproxy.cfg`.

| Host header | Path | Must be answered by |
| --- | --- | --- |
| `localhost:8080` | `/` | `web` |
| `localhost:8080` | `/api/users` | `api` |
| `localhost:8080` | `/api/admin/users` | `admin` |
| `localhost:8080` | `/apidocs` | `web` |
| `admin.localhost:8080` | `/` | `admin` |
| `admin.localhost` | `/` | `admin` |
| `admin.localhost:8080` | `/api/users` | `admin` |

## Useful commands

```sh
curl -sI -H 'Host: admin.localhost:8080' http://localhost:8080/ | grep -i x-backend
curl -s -H 'Host: admin.localhost:8080' http://localhost:8080/ | grep -E '^(Hostname|Host):'
docker compose logs haproxy          # each line shows frontend and backend/server
docker compose exec haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg
docker compose restart haproxy       # apply a fix
```

## Hints

<details><summary>Hint 1</summary>

For `/api/admin/users`, evaluate every `use_backend` line in order, by hand. Which condition is true **first**?

</details>

<details><summary>Hint 2</summary>

Look at the exact `Host:` line the app prints for `-H 'Host: admin.localhost:8080'`. Then look at what `hdr(host) -i admin.localhost` compares it with. A converter can cut the header at the `:`.

</details>

<details><summary>Hint 3</summary>

Once the host ACL matches, try the last row of the table. Where does the host rule sit relative to the `/api/` rule?

</details>

Solution: [SOLUTION.md](SOLUTION.md)
