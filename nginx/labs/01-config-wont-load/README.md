# Lab 01 — Config Won't Load

**Level:** 🟢 Beginner · **Time:** ~10 min

## Scenario

A teammate edited the site config and pushed it. Now the container starts and immediately exits. The site is down.

## Start

```sh
docker compose up -d
docker compose ps     # nginx is not running
./verify.sh           # fails
```

## Your task

Make `./verify.sh` pass. Change only `nginx.conf`.

## Useful commands

```sh
docker compose logs nginx                   # why did it exit?
docker compose run --rm nginx nginx -t      # test config without keeping a container
docker compose up -d                        # start again after a fix
```

`docker compose exec` does not work here: it needs a running container, and this one keeps crashing. `run --rm` starts a throwaway container with the same config.

## Hints

<details><summary>Hint 1</summary>

There is more than one problem. Nginx stops at the first error it finds, so fix, test, and repeat.

</details>

<details><summary>Hint 2</summary>

Read the error message word by word. One error names a directive that does not exist. The other is about the number of arguments a directive got.

</details>

<details><summary>Hint 3</summary>

The line number in an "invalid number of arguments" error can point to the line **after** the real mistake.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
