# Lab 03 — Quadlet Unit Not Generated

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Scenario

Someone converted the website from `podman run` to Quadlet. The file is there:

```
# ls /etc/containers/systemd/
web.container
# systemctl start web
Failed to start web.service: Unit web.service not found.
# systemctl daemon-reload
# systemctl start web
Failed to start web.service: Unit web.service not found.
```

The journal shows nothing useful.

## Start

```sh
docker compose up -d --build
./verify.sh       # fails
docker compose exec box bash
```

## Your task

Make `./verify.sh` pass: `web.service` is generated, starts at boot **without a manual `systemctl start`**, and nginx answers on port 8080.

Constraints:

1. Fix `quadlet/web.container`, then `docker compose up -d --build` and `./verify.sh`.
2. No plain `.service` file instead of Quadlet.

## Useful commands

```sh
cat /etc/containers/systemd/web.container
/usr/libexec/podman/quadlet -dryrun
/usr/lib/systemd/system-generators/podman-system-generator --dryrun     # the same program
ls /run/systemd/generator/
systemctl list-units --all 'web*'
man podman-systemd.unit       # if man pages are installed; else docs.podman.io
```

## Hints

<details><summary>Hint 1</summary>

The generator runs at boot and on `daemon-reload`, before systemd loads any unit. If it rejects a file, there is simply no unit. Run it yourself with `-dryrun`: it prints its errors.

</details>

<details><summary>Hint 2</summary>

Quadlet accepts only the keys it knows in `[Container]`. The option of `podman run` is `--publish`.

</details>

<details><summary>Hint 3</summary>

`Port=` must be `PublishPort=`. After that, `systemctl start web` works. Does it still run after `docker compose restart`? Compare with `web.container` in [usecase 05](../../usecases/05-quadlet/): something is missing at the end.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
