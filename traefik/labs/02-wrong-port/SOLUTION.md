# Solution — Lab 02

## Root cause

The labels never say which port the app listens on, so Traefik detects it from the container's exposed ports. The rule is: one exposed port is used as is; with **several, Traefik uses the lowest one**.

The container exposes more ports than the compose file suggests:

```sh
docker inspect $(docker compose ps -q app) --format '{{json .Config.ExposedPorts}}'
```

```json
{"80/tcp":{},"8080/tcp":{},"9000/tcp":{}}
```

- `80` comes from the `traefik/whoami` image's own `EXPOSE` instruction. You never wrote it, but it counts.
- `8080` is the stale entry in `expose`.
- `9000` is the real port.

Traefik picks `80`, the lowest. Nothing listens there, the connection is refused immediately, and Traefik answers `502 Bad Gateway`. The service in the API shows it:

```sh
curl -s localhost:8081/api/http/services | jq '.[] | select(.provider=="docker") | .loadBalancer.servers'
```

```json
[ { "url": "http://172.18.0.3:80" } ]
```

With `--log.level=DEBUG`, the Traefik log also contains the Go error for each failed request, ending in `connect: connection refused` for that address.

Note also the service name: with no service label, Traefik generated one from the Compose service and project, `app-02-wrong-port@docker`.

## Fix

```diff
   app:
     image: traefik/whoami
     hostname: app
     command: ["--port", "9000"]
-    expose:
-      - "8080"   # old port, before the move to 9000
-      - "9000"
     labels:
       - "traefik.enable=true"
       - "traefik.http.routers.app.rule=Host(`app.localhost`)"
       - "traefik.http.routers.app.entrypoints=web"
+      - "traefik.http.services.app.loadbalancer.server.port=9000"
```

```sh
docker compose up -d
./verify.sh
```

The label is the actual fix. Removing the stale `expose` entries is cleanup: they are misleading documentation now, and `expose` is not needed for container-to-container traffic on a Compose network anyway. Removing only `8080` would not have helped, because the image's port `80` is still lower than `9000`.

The router has no `service=` label and does not need one: the container defines exactly one service (`app`), so its routers use it.

## Lesson

- Without `loadbalancer.server.port`, Traefik guesses the port: the only exposed port, or the **lowest** of several. Ports declared by the image (`EXPOSE`) count, not just `expose:` in your compose file.
- Always set `traefik.http.services.<name>.loadbalancer.server.port` explicitly. It also gives the service a stable name you choose.
- `502` from Traefik means a router matched but the backend connection failed. `/api/http/services/<name>` shows the exact URL Traefik used: compare its port with what the app listens on.
- The port in the label is the port **inside** the container, never a host-published port.
