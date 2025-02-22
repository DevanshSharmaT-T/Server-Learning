# Lab 01 — Config Won't Load

**Level:** 🟢 Beginner · **Time:** ~10 min

## Scenario

A teammate tidied up the landing page's Caddyfile and pushed it. Now the container starts and immediately exits. The site is down.

## Start

```sh
docker compose up -d
docker compose ps -a  # caddy has exited
./verify.sh           # fails
```

## Your task

Make `./verify.sh` pass. Change only the `Caddyfile`.

The finished site must serve the files in `site/`, and missing pages must return a short `404 Not Found` text from the `handle_errors` block.

## Useful commands

```sh
docker compose logs caddy                   # why did it exit?
docker compose run --rm caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
docker compose run --rm caddy caddy fmt /etc/caddy/Caddyfile    # print a formatted version
docker compose up -d                        # start again after a fix
```

`docker compose exec` does not work here: it needs a running container, and this one keeps exiting. `run --rm` starts a throwaway container with the same files mounted.

Caddy's error messages are long chains (`adapting config using caddyfile: ...`). Read the **end** of the message, and look for `Caddyfile:<line>`.

## Hints

<details><summary>Hint 1</summary>

There is more than one problem. Caddy stops at the first error it finds, so fix, validate, and repeat.

</details>

<details><summary>Hint 2</summary>

The first error is about structure, not about any particular directive: Caddy reached the end of the file while it was still inside a block. Count the `{` and the `}`.

</details>

<details><summary>Hint 3</summary>

The second error names a directive Caddy does not know. Compare its spelling with the [directive list](https://caddyserver.com/docs/caddyfile/directives).

</details>

Solution: [SOLUTION.md](SOLUTION.md)
