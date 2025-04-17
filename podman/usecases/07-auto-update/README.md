# 07 — Build an Image and Auto-Update

**Level:** 🔴 Advanced · **Time:** ~40 min

## Goal

Build your own image with `podman build`, run it with Quadlet, and let `podman auto-update` replace the running container whenever a newer image exists, the Podman way to deploy without a CI agent on the server or a daemon to call.

## Diagram

```
 /root/app/ (Containerfile, index.html)
      │ podman build -t localhost/app:latest
      v
 localhost/app:latest ── new image ID ─┐
                                       │ podman auto-update  (by hand, or the daily timer)
                                       │   compares: image of the running container
                                       │             vs. image the tag points to now
                                       v
 app.service (Quadlet, AutoUpdate=local) ── restart ──> container "app" on the new image
                                                         :80 <── 127.0.0.1:8080
```

## Files

| File | Purpose |
| --- | --- |
| `Dockerfile` | Same base as every setup here, plus the files below; enables `podman-auto-update.timer` |
| `docker-compose.yml` | One service, `box` |
| `app/Containerfile`, `app/index.html` | The app: nginx with one page. Copied to `/root/app/` |
| `units/app-image.service` | A plain systemd oneshot: builds `localhost/app:latest` if it is missing |
| `quadlet/app.container` | Runs the image, `AutoUpdate=local` |
| `verify.sh` | Builds a new version, runs `auto-update`, checks the new page |

## Run

```sh
docker compose up -d --build
docker compose exec box bash
systemctl status app-image app     # the first boot pulls nginx and builds: give it a minute
curl -s http://127.0.0.1:8080/     # app version 1
```

## Walkthrough

### Build

```Dockerfile
FROM docker.io/library/nginx:stable-alpine
COPY index.html /usr/share/nginx/html/index.html
```

```sh
cd /root/app
podman build -t localhost/app:latest .
podman images
podman image history localhost/app:latest
```

`podman build` reads `Containerfile` (or `Dockerfile`) with the same syntax as Docker. It uses Buildah's code inside Podman; no build daemon either. Local images have the registry name `localhost/`.

### Who builds at boot?

`app.container` needs the image before it can start. `units/app-image.service`:

```ini
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/sh -c 'podman image exists localhost/app:latest || podman build -t localhost/app:latest /root/app'
```

and in `app.container`:

```ini
[Unit]
Requires=app-image.service
After=app-image.service
```

Quadlet units and plain units mix freely: `[Unit]` dependencies work as in any service. (Podman 5 also has `.build` Quadlet files for this; a plain oneshot shows what happens.)

### The auto-update label

```ini
[Container]
Image=localhost/app:latest
AutoUpdate=local
```

`AutoUpdate=local` becomes the label `io.containers.autoupdate=local` on the container:

```sh
podman inspect app --format '{{index .Config.Labels "io.containers.autoupdate"}}'
podman auto-update --dry-run
```

```
UNIT         CONTAINER         IMAGE                 POLICY  UPDATED
app.service  1a2b3c4d5e6f (app)  localhost/app:latest  local   false
```

| Policy | Checks | Typical use |
| --- | --- | --- |
| `local` | Does the local tag now point to a different image than the container runs? | Images built on the server |
| `registry` | Does the registry have a newer digest for this tag? Needs a fully qualified name | `docker.io/...:stable`, your own registry |

Only containers started by systemd units can be updated: `auto-update` restarts the **unit** (it finds it through the `PODMAN_SYSTEMD_UNIT` variable Quadlet sets).

### Release version 2

```sh
echo '<h1>app version 2</h1>' > /root/app/index.html
podman build -t localhost/app:latest /root/app
curl -s http://127.0.0.1:8080/              # still version 1: the container runs the old image
podman auto-update --dry-run                # UPDATED: pending
podman auto-update                          # UPDATED: true
curl -s http://127.0.0.1:8080/              # version 2
journalctl -u app -n 20
podman images                               # the old image is now <none>
podman image prune -f
```

### Automatically

```sh
systemctl list-timers podman-auto-update.timer
systemctl cat podman-auto-update.timer podman-auto-update.service
```

The timer runs `podman auto-update` daily (with a random delay of up to 15 minutes), then `podman image prune -f`. The `Dockerfile` enables it; the Debian package ships it disabled. For `registry` images, that is the whole deployment: push a new image to the registry, and every server pulls it within a day.

### Rollback

`podman auto-update` restarts the unit with the new image. If the **restart fails**, it goes back to the previous image and restarts again (`--rollback`, on by default). "Fails" means the unit does not reach "started": with the default `Notify` mode, the unit is started as soon as the container runs, even if the app inside crashes a second later. To roll back on a broken app, make "started" mean "healthy":

```ini
[Container]
HealthCmd=wget -q -O /dev/null http://127.0.0.1/
HealthInterval=5s
Notify=healthy
```

Now the unit becomes active only after the first passing health check.

## Verify

```sh
./verify.sh
```

It builds a version with a `verify-<timestamp>` page and updates to it.

## Gotchas

- **Nothing happens on `podman auto-update`**: the container was not started by a systemd unit, or has no `io.containers.autoupdate` label. Check `podman auto-update --dry-run`.
- **`registry` with a short name** is not allowed: use the full image name.
- **`latest` without auto-update** never changes by itself: a running container keeps its image ID until it is recreated.
- **Rollback only works for failures systemd can see**: see the rollback section above.

## Try next

- Add the three health lines above to `quadlet/app.container`, rebuild the box, then build a broken image (`echo 'events {} http { server { listen 81; } }' > nginx.conf`, `COPY nginx.conf /etc/nginx/nginx.conf`) and run `podman auto-update`. Expect `rolled back`; the page stays on the old version.
- `podman auto-update --format json`.
- Push the image to a local registry (`docker.io/library/registry:2` as another Quadlet) and switch to `AutoUpdate=registry`.

## Clean up

```sh
docker compose down -v
```
