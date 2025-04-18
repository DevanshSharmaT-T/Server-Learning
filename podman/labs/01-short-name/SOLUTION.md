# Solution — Lab 01

## Root cause

```
# journalctl -u web -n 5 -o cat
Error: short-name "nginx:stable-alpine" did not resolve to an alias and no unqualified-search registries are defined in "/etc/containers/registries.conf"
web.service: Main process exited, code=exited, status=125/n/a
```

(The exact systemd lines vary between versions.)

`nginx:stable-alpine` is a **short name**: no registry. Docker has exactly one default registry, Docker Hub, and silently adds `docker.io/library/`. Podman can pull from any registry and refuses to guess. It tries, in this order:

1. An **alias** in `registries.conf.d/*.conf` (`[aliases]`). Debian's `shortnames.conf` has aliases for a few names: `alpine`, `debian`, `ubuntu`, `busybox`, `python`, ... but **not** `nginx`. That is why `podman run alpine` worked.
2. The **search registries** in `unqualified-search-registries`. Debian's `registries.conf` defines none; every line is a comment.

Neither matches, so Podman stops. Exit status 125 is Podman's own "error before the container started".

Why not just add `docker.io` as a search registry? With several search registries, the first one that has an image with that name wins. An attacker who publishes `nginx` on a registry earlier in the list gets their image run on your server. That is the "squatting" problem short-name aliases and full names avoid.

## Fix

```diff
 # units/web.service
-ExecStart=/usr/bin/podman run --rm --name web -p 8080:80 nginx:stable-alpine
+ExecStart=/usr/bin/podman run --rm --name web -p 8080:80 docker.io/library/nginx:stable-alpine
```

```sh
docker compose up -d --build
./verify.sh
```

On a running server:

```sh
sed -i 's| nginx:stable-alpine| docker.io/library/nginx:stable-alpine|' /etc/systemd/system/web.service
systemctl daemon-reload
systemctl restart web
```

An alias in `/etc/containers/registries.conf.d/50-local.conf` would also work, but every other server needs it too. A full name works everywhere.

## Lesson

- **Always write full image names** in units, Quadlet files, Kubernetes YAML and scripts: `registry/namespace/name:tag`. Docker Hub's official images live in `docker.io/library/`.
- `podman run alpine` working proves nothing: it may be an alias.
- `podman image inspect <image> --format '{{.RepoTags}}'` shows the full name of what you have.
- With several search registries, Podman asks on a terminal which one to use. Without a terminal it tries them in order, or, with `short-name-mode = "enforcing"`, fails with `short-name resolution enforced but cannot prompt without a TTY`.
