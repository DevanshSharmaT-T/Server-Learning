# Solution — Lab 04

## Root cause

Two problems, both about what goes into `COPY . .`.

1. **Instruction order defeats the cache.** The `Dockerfile` copies the whole project, then installs dependencies:

   ```dockerfile
   COPY . .
   RUN xargs apk add --no-cache < packages.txt && ... && sleep 15
   ```

   Editing `app.py` changes the content of `COPY . .`, so that step misses the cache, and **every step after it** runs again, including the slow install that does not even use `app.py`. In `--progress=plain` output the install step shows its full run time instead of `CACHED`:

   ```
   #9 [4/5] RUN xargs apk add --no-cache < packages.txt ...
   #9 ... installing dependencies (simulated slow step)...
   #9 DONE 16.2s
   ```

   (Step numbers and times differ on your machine.)

2. **No `.dockerignore`.** The entire folder is the build context. Before any step runs, the CLI sends all of it to the builder (the `transferring context` line shows hundreds of MB here), and `COPY . .` then puts `test-data/` (300 MB, plus any real customer data in a real project) into the image, where anyone who pulls it can read it. It also means editing **any** file in the folder, even `README.md`, invalidates `COPY . .`.

## Fix

```diff
 # Dockerfile
 WORKDIR /app

-# Copy the project into the image.
-COPY . .
-
-# Install dependencies. The sleep simulates a real dependency install
-# (npm ci, pip install, bundle install...), which often takes minutes.
+# Dependencies first: copy only the file the install needs, so this layer
+# and the install below stay cached until packages.txt itself changes.
+COPY packages.txt .
+
+# The sleep simulates a real dependency install
+# (npm ci, pip install, bundle install...), which often takes minutes.
 RUN xargs apk add --no-cache < packages.txt \
  && echo "installing dependencies (simulated slow step)..." \
  && sleep 15

 RUN adduser -D -H -u 10001 app
+
+# Code last: it changes on every commit, and only this step re-runs.
+COPY . .
+
 USER app
```

New file `.dockerignore`:

```
# Test data and other things the image does not need
test-data/
.git
.gitignore
Dockerfile
.dockerignore
README.md
SOLUTION.md
verify.sh
```

```sh
docker build -t learn-docker/lab04 .
./verify.sh
```

Now a code change rebuilds in about a second: every step up to `COPY . .` is `CACHED`, and only the final copy runs. The context transfer shrinks from hundreds of MB to a few KB.

## Lesson

- Order Dockerfile instructions from least to most frequently changing: base image, system packages, dependency manifest + install, then source code.
- Copy only what each step needs. For dependencies that is the manifest and lock file (`package.json` + `package-lock.json`, `requirements.txt`, `go.mod` + `go.sum`, `Gemfile` + `Gemfile.lock`).
- Always add a `.dockerignore`. It speeds up every build, stops unrelated edits from busting the cache, and keeps test data, `.git`, and secrets such as `.env` out of your images.
- `docker build --progress=plain` shows exactly which steps were `CACHED`. Check it whenever builds feel slow, before blaming Docker.
- For really expensive installs, BuildKit cache mounts keep the package manager's download cache between builds even when the step must re-run: `RUN --mount=type=cache,target=/root/.cache/pip pip install -r requirements.txt`.
