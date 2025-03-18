# Solution — Lab 01

## Root cause

Two problems, one hiding the other.

1. **The main process ends right away (exit code 0).**

   ```
   $ docker compose ps -a
   NAME                    ...   STATUS
   learn-docker-lab01-app-1  ...   Exited (0) 3 seconds ago

   $ docker compose logs app
   app-1  | start.sh: starting greeting service on port 8000
   app-1  | start.sh: done
   ```

   `CMD ["sh", "/app/start.sh"]` makes `sh` PID 1. The script starts Python **in the background** (`python3 app.py &`), prints "done", and reaches its end. `sh` exits with status 0, and a container lives only as long as its PID 1: Docker stops the container, and the kernel kills the still-starting Python process with it. No error anywhere, because nothing failed. The script simply finished. (Occasionally Python is fast enough to print problem 2's error line before it is killed. That is a race, which is exactly why you cannot rely on background processes in a container.)

   Even if the script waited (for example with `wait` at the end), `sh` would stay PID 1 and would not pass `docker stop`'s `SIGTERM` on to Python, so every stop would take 10 seconds and end in `SIGKILL`.

2. **A required setting is missing (exit code 1).** Once Python runs in the foreground, it gets far enough to check its configuration:

   ```
   $ docker compose logs app
   app-1  | start.sh: starting greeting service on port 8000
   app-1  | ERROR: the GREETING environment variable is not set
   ```

   `Exited (1)`. The app requires `GREETING` and nothing sets it.

## Fix

```diff
 # start.sh
 echo "start.sh: starting greeting service on port 8000"
 cd /app
-python3 app.py &
-echo "start.sh: done"
+exec python3 app.py
```

`exec` replaces the shell process with Python. Python becomes PID 1, keeps the container alive as long as it runs, and receives `SIGTERM` from `docker stop` directly. Nothing after an `exec` line ever runs, so the "done" line goes.

```diff
 # docker-compose.yml
   app:
     build: .
     image: learn-docker/lab01-app
+    environment:
+      GREETING: "Hello from a container that stays up"
     ports:
       - "8080:8000"
```

```sh
docker compose up -d --build
./verify.sh
time docker compose stop      # well under a second: SIGTERM reaches Python
```

An equally valid fix for the first problem is to drop the wrapper and use `CMD ["python3", "app.py"]` in the `Dockerfile`. Keep a wrapper script only when it does real setup work, and then always end it with `exec`.

## Lesson

- A container runs exactly as long as its PID 1. Anything that daemonizes, backgrounds itself (`&`), or is a one-shot command ends the container, with exit code 0.
- The exit code tells you where to look: `0` means "nothing kept running", `1` means "read the app's logs", `126`/`127` mean "the command itself could not be started", `137` means "killed" (OOM or stop timeout).
- `docker compose logs` works on stopped containers; `docker compose run --rm <service> sh` gives you a shell in the same image when `exec` cannot.
- Wrapper scripts must end with `exec <app>`, so the app is PID 1 and receives signals.
- Fail fast and loudly on missing configuration, like `app.py` does. A clear error message in the logs turns a mystery into a one-line fix.
