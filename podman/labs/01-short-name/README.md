# Lab 01 — Short Name Not Resolved

**Level:** 🟢 Beginner · **Time:** ~15 min

## Scenario

A colleague moved the company website from a Docker host to this Podman server. On the old host `docker run nginx:stable-alpine` always worked, so they wrote `web.service` with the same command. It is enabled, and `systemctl status web` keeps flipping between `activating` and `failed`:

```
# systemctl status web
● web.service - Website in a Podman container
     Loaded: loaded (/etc/systemd/system/web.service; enabled; preset: enabled)
     Active: activating (auto-restart) (Result: exit-code) since ...
```

"`podman run alpine` works fine," they say. "So Podman can pull from Docker Hub."

## Start

```sh
docker compose up -d --build
./verify.sh       # fails
docker compose exec box bash
```

## Your task

Make `./verify.sh` pass: `web.service` enabled and active right after boot, the container `web` running nginx, answering on port 8080.

Constraints:

1. Fix the files in this directory (`units/web.service`), then `docker compose up -d --build` and `./verify.sh`.
2. Do not add search registries to `/etc/containers/registries.conf`.

## Useful commands

```sh
systemctl status web
journalctl -u web -n 30 --no-pager
podman pull nginx:stable-alpine
podman pull alpine
grep -v '^#' /etc/containers/registries.conf | grep -v '^$'
ls /etc/containers/registries.conf.d/
```

## Hints

<details><summary>Hint 1</summary>

Read the journal, not only the status. The error comes from `podman run`, before any container exists.

</details>

<details><summary>Hint 2</summary>

`podman pull alpine` works and `podman pull nginx` does not. Search `/etc/containers/registries.conf.d/shortnames.conf` for both names.

</details>

<details><summary>Hint 3</summary>

Write the image name with registry and namespace: `docker.io/library/nginx:stable-alpine`.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
