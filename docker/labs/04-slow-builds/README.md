# Lab 04 — Slow Builds

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Scenario

The team's CI pipeline takes forever, and so does every local rebuild. "Docker is just slow," someone says. Every one-line code change waits for the full dependency install. The build also starts with a long pause before the first step, and the security team found the QA team's test dataset inside the production image.

## Start

Create a large file that stands in for a big test dataset (300 MB of zeros; it is ignored by git):

```sh
dd if=/dev/zero of=test-data/big-fixture.bin bs=1048576 count=300
```

Build, then make a one-line code change and build again. Watch the timing and the steps:

```sh
docker build -t learn-docker/lab04 .
echo "# trivial change" >> app.py
docker build --progress=plain -t learn-docker/lab04 .
./verify.sh                # fails (takes about a minute while unsolved)
```

Undo the change to `app.py` when you are done looking (delete the last line).

## Your task

Make `./verify.sh` pass:

1. After a code-only change, the dependency step (the `RUN` with `apk add`) must come from the cache.
2. The test data must not end up in the image.

Change only the `Dockerfile` and add a `.dockerignore`. Keep the dependency step itself (including its `sleep`) as it is: it simulates a genuinely slow install.

## Useful commands

```sh
docker build --progress=plain -t learn-docker/lab04 .       # every step, with CACHED / DONE and timings
docker run --rm learn-docker/lab04 ls -la /app               # what got copied into the image
docker run --rm learn-docker/lab04 du -sh /app               # how big it is
docker image history learn-docker/lab04                      # layers and their sizes
```

At the top of a build, look for the line that transfers the build context (`transferring context: ...`). It shows how much data is sent to the builder before any step runs.

## Hints

<details><summary>Hint 1</summary>

Docker reuses a cached step only if that step **and every step before it** are unchanged. For `COPY`, "unchanged" means every copied file has the same content. What does `COPY . .` copy, and what happens to it when you edit `app.py`?

</details>

<details><summary>Hint 2</summary>

The dependency step only needs one file: `packages.txt`. Copy just that file first, install, and copy the rest of the code afterwards.

</details>

<details><summary>Hint 3</summary>

Everything in the folder you pass to `docker build` is the build context, and `COPY . .` copies all of it. A `.dockerignore` file next to the `Dockerfile` excludes paths from the context: `test-data/`, and while you are at it `.git`, `.gitignore`, `Dockerfile`, `verify.sh`, `README.md`, `SOLUTION.md`.

</details>

Solution: [SOLUTION.md](SOLUTION.md)

## Clean up

```sh
rm -f test-data/big-fixture.bin
docker image rm learn-docker/lab04 learn-docker/lab04:verify
docker builder prune          # optional: frees the build cache this lab created (asks for confirmation)
```
