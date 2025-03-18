# Solution — Lab 02

## Root cause

The volume exists, but it is mounted at the wrong path.

```
$ docker compose logs app
app-1  | notes service: storing notes in /var/lib/notes/notes.txt
```

The app writes to `/var/lib/notes` (from `ENV DATA_DIR=/var/lib/notes` in the `Dockerfile`). The volume is mounted at `/app/data`, a directory nobody uses:

```sh
docker compose exec app ls -A /app/data       # prints nothing: the volume is empty
docker diff $(docker compose ps -q app)
```

```
C /var
C /var/lib
C /var/lib/notes
A /var/lib/notes/notes.txt
```

(Abridged; you may see a few more lines.) `docker diff` lists the notes file as added (`A`) to the **container's writable layer**. `docker compose down` removes the container and that layer with it. The next `up` creates a new container from the clean image, with an empty `/var/lib/notes`. The volume survived perfectly, empty, at a path the app never touches.

(Recreating a container for any reason has the same effect: `docker compose up -d` after a config or image change, `docker rm`, `--force-recreate`.)

## Fix

```diff
 # docker-compose.yml
     volumes:
       # Persistent storage for the notes, so they survive redeploys.
-      - notes:/app/data
+      - notes:/var/lib/notes
```

```sh
docker compose up -d
./verify.sh
```

Why ownership works out: the image creates `/var/lib/notes` owned by the non-root `app` user. When an **empty** named volume is mounted over a directory that exists in the image, Docker copies that directory's contents and ownership into the volume first, so the app can write to it. (A bind mount would not get this treatment: the host directory's owner applies as-is.)

If the app logs `Permission denied` after the change, the existing volume had already been initialized with root ownership while it was mounted at `/app/data`. Recreate it (this deletes the volume, which holds nothing useful here):

```sh
docker compose down -v
docker compose up -d
```

## Lesson

- A volume protects only the path it is mounted at. Mount it at **exactly** the directory the application writes to, and confirm with `docker inspect -f '{{json .Mounts}}' <container>`.
- `docker diff <container>` shows everything written to the writable layer, which is everything you will lose on recreate. Run it on a container that has been in use for a while: it is a cheap audit.
- Find the real data path from the app's logs, its config, or the image's documentation (for official images, the Docker Hub page lists it: `/var/lib/postgresql/data` for PostgreSQL, `/data` for Redis, `/var/lib/mysql` for MySQL).
- Make the data path explicit in one place (`DATA_DIR`) and log it at startup, like this app does.
- Test the redeploy before you need it: write data, `down`, `up`, read it back. That is all `verify.sh` does.
