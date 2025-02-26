# Lab 01 — Config Won't Load

**Level:** 🟢 Beginner · **Time:** ~10 min

## Scenario

A teammate "tidied up" the HAProxy config: renamed a backend and retyped the defaults. Now the container starts and immediately exits. The site is down.

## Start

```sh
docker compose up -d
docker compose ps -a    # haproxy has exited
./verify.sh             # fails
```

## Your task

Make `./verify.sh` pass. Change only `haproxy.cfg`.

## Useful commands

```sh
docker compose logs haproxy                                                     # why did it exit?
docker compose run --rm haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg   # check config without keeping a container
docker compose up -d                                                            # start again after a fix
```

`docker compose exec` does not work here: it needs a running container, and this one keeps exiting. `run --rm` starts a throwaway container with the same config and volumes.

## Hints

<details><summary>Hint 1</summary>

Look for lines starting with `[ALERT]`. Each one gives a file name and a line number in square brackets: `parsing [/usr/local/etc/haproxy/haproxy.cfg:<line>]`.

</details>

<details><summary>Hint 2</summary>

There is more than one problem. HAProxy checks the config in stages: first it parses every line, then it checks that the names you refer to actually exist. The second kind of error only shows up once the first kind is fixed.

</details>

<details><summary>Hint 3</summary>

`default_backend` refers to a backend **by name**. Names must match exactly.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
