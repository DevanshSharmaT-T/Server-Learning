# Podman Cheatsheet

## This section's containers

```sh
docker compose up -d --build                     # build, boot systemd
docker compose exec box bash                     # root shell "on the server"
docker compose exec -u alice box bash            # alice's shell (rootless)
docker compose exec box journalctl -u <unit> -f
docker compose down                              # stop, keep pulled images
docker compose down -v                           # remove the storage volumes too
```

## Containers

```sh
podman run -d --name web -p 8080:80 docker.io/library/nginx:stable-alpine
podman run --rm -it docker.io/library/alpine:3.21 sh
podman ps [-a] [--pod]
podman logs [-f] [--tail 50] <c>
podman exec -it <c> sh
podman stop | start | restart | kill <c>
podman rm [-f] <c>
podman inspect <c> --format '{{.State.Status}} {{.NetworkSettings.IPAddress}}'
podman top <c> user huser                        # user inside / on the host
podman stats --no-stream
podman events
```

## Images

```sh
podman pull docker.io/library/nginx:stable-alpine
podman images
podman build -t localhost/app:latest .
podman image history <img>
podman tag <img> <registry>/<name>:<tag>; podman push <registry>/<name>:<tag>
podman save -o img.tar <img>; podman load -i img.tar
podman image prune [-a]
```

## Networks and volumes

```sh
podman network create appnet                     # DNS on
podman network ls; podman network inspect <net>
podman run --network appnet --network-alias api ...
podman volume create data
podman volume inspect data --format '{{.Mountpoint}}'
podman volume export data > data.tar; podman volume import data data.tar
```

## Pods and Kubernetes YAML

```sh
podman pod create --name p -p 8080:80
podman run -d --pod p <image>
podman pod ps; podman pod stop | start | rm -f p
podman kube generate p -f p.yaml
podman kube play p.yaml [--replace]
podman kube down p.yaml
```

## Rootless

```sh
grep $USER /etc/subuid /etc/subgid
podman unshare cat /proc/self/uid_map
podman unshare chown -R 1000:1000 ~/dir          # owner as seen inside the container
podman run --userns=keep-id ...
loginctl enable-linger <user>                    # as root
podman system migrate                            # after /etc/subuid changes
```

## Quadlet

```sh
# rootful:  /etc/containers/systemd/*.container|.volume|.network|.pod|.kube|.image|.build
# rootless: ~/.config/containers/systemd/
/usr/libexec/podman/quadlet -dryrun [-user]      # generated units, or errors
systemctl [--user] daemon-reload
systemctl [--user] start | stop | restart | status <name>
systemctl [--user] cat <name>                    # the generated unit
journalctl -u <name>                             # rootless, as root: journalctl --user-unit <name>
```

```ini
[Container]
Image=docker.io/library/nginx:stable-alpine
ContainerName=web
PublishPort=8080:80
Volume=site.volume:/usr/share/nginx/html:ro
Network=app.network
AutoUpdate=registry

[Service]
Restart=always
TimeoutStartSec=300

[Install]
WantedBy=multi-user.target                       # rootless: default.target
```

## Updates

```sh
podman auto-update --dry-run
podman auto-update
systemctl enable --now podman-auto-update.timer
```

## Docker compatibility

```sh
alias docker=podman
systemctl enable --now podman.socket             # /run/podman/podman.sock
export DOCKER_HOST=unix:///run/podman/podman.sock
podman compose up -d                             # calls docker-compose or podman-compose
```

## System

```sh
podman version; podman info
podman system df
podman system prune [-a] [--volumes]
podman system check
podman system reset                              # deletes everything of this user
```

## Config files

| File | For |
| --- | --- |
| `/etc/containers/registries.conf`, `registries.conf.d/` | Registries, short names, mirrors |
| `/etc/containers/policy.json` | Allowed images, signatures |
| `/etc/containers/storage.conf` | Storage driver and paths |
| `/etc/containers/containers.conf` | Container defaults |
| `~/.config/containers/` | Per-user versions of all of these |
