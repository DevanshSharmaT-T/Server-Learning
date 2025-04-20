# Solution — Lab 02

## Root cause

```
# podman exec client wget -qO- http://api/
wget: bad address 'api'
# podman network inspect podman --format '{{.DNSEnabled}}'
false
```

Without `Network=`, both containers are on Podman's default network `podman`. It has **no DNS**: no aardvark-dns answers container names there. Docker's default `bridge` network behaves the same; Podman keeps that for compatibility.

Docker Compose hides this, because it creates a network for every project (`<project>_default`) and puts all services on it. Quadlet does what the file says, and the files say nothing about a network.

## Fix

A new file, `quadlet/app.network`:

```ini
# A network with DNS. Podman calls it systemd-app.
[Network]
```

and in both `.container` files:

```diff
 [Container]
 Image=docker.io/library/nginx:stable-alpine
 ContainerName=api
+Network=app.network
```

```diff
 [Container]
 Image=docker.io/library/alpine:3.21
 ContainerName=client
+Network=app.network
 Exec=...
```

```sh
docker compose up -d --build
./verify.sh
```

On a running server: create the file in `/etc/containers/systemd/`, add the lines, `systemctl daemon-reload`, `systemctl restart api client`.

`Network=app.network` (with the suffix) refers to the Quadlet file: the network is named `systemd-app`, and both services get `Requires=` and `After=` on `app-network.service`, so it exists before they start. `Network=mynet` without the suffix would mean an existing Podman network of that name, created by someone else.

The client finds `api` by its **container name**, which is why `ContainerName=api` matters: without it the name would be `systemd-api`.

## Lesson

- **Containers that talk to each other need a network you created.** The default network has no DNS, in Podman and in Docker.
- `bad address` / `Could not resolve host` / `Name does not resolve` between containers: compare `podman inspect --format '{{.NetworkSettings.Networks}}'` of both, and check `DNSEnabled` of the network.
- Quadlet is not Compose: nothing is implied. Networks, volumes and dependencies are all explicit files and keys.
