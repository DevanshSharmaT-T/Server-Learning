# Troubleshooting

First steps, always:

```sh
docker compose logs traefik                     # errors from providers and config
curl -s localhost:8081/api/overview             # any routers/services with errors?
curl -v -H 'Host: app.localhost' http://localhost:8080/   # what exactly comes back?
```

Then open the dashboard (<http://localhost:8081/dashboard/>): a router shown in red, or missing entirely, explains most problems.

A note on log wording: Traefik v3's log format and some messages change between versions. Where this page quotes text, it is either the HTTP response body Traefik sends (stable) or an error from Go or Docker that Traefik passes through. For everything else the symptom is described instead. Search the log for the key words given.

If you do not see enough detail, restart Traefik with `--log.level=DEBUG`.

---

## `404 page not found`

```
$ curl -i -H 'Host: app.localhost' http://localhost:8080/
HTTP/1.1 404 Not Found
Content-Type: text/plain; charset=utf-8
...
404 page not found
```

**Cause:** No router matched the request. The request never left Traefik. (If the 404 page looks different, for example HTML from your framework, then a router **did** match and the backend answered 404. That is a [wrong path](#backend-sees-the-wrong-path) problem instead.)

Why no router matched, in order of likelihood:

1. **The container is not exposed.** With `exposedByDefault=false` it needs `traefik.enable=true`. See [container not picked up](#container-not-picked-up) and [Lab 01](../labs/01-service-not-found/).
2. **The rule does not match what you sent.** `` Host(`app.localhost`) `` does not match `curl http://localhost:8080/`, because that sends `Host: localhost:8080`. Send the right Host header (`-H 'Host: app.localhost'`) or use `curl http://app.localhost:8080/` (modern curl resolves `*.localhost` to `127.0.0.1` itself).
3. **Wrong entrypoint.** The router has `entrypoints=websecure` and you sent plain HTTP to `web`, or the reverse.
4. **The router has an error.** A router that references a missing middleware or service is not served at all. Look for it in the dashboard (red) or in `/api/http/routers`. The error reads like `middleware "x@docker" does not exist` or `the service "x@docker" does not exist`. Fix the name, or add the `@provider` suffix if it is defined by another provider (see [config anatomy](03-config-anatomy.md#referencing-across-providers-provider)).
5. **TLS router, HTTP request.** A router with `tls=true` only serves HTTPS.

Check what Traefik built:

```sh
curl -s localhost:8081/api/http/routers | jq '.[] | {name, rule, entryPoints, status, error}'
```

---

## Container not picked up

**Symptom:** The router you defined in labels does not appear in the dashboard or `/api/http/routers` at all.

**Causes and fixes:**

1. **Missing `traefik.enable=true`** while `--providers.docker.exposedbydefault=false`. Add the label, then `docker compose up -d <service>`.
2. **Labels changed but container not recreated.** Labels are set when the container is created. `docker compose restart` does **not** apply new labels; `docker compose up -d` does.
3. **Container not running or not healthy.** If the image or compose file defines a `healthcheck`, Traefik ignores the container while Docker reports it `starting` or `unhealthy`. Check `docker compose ps`.
4. **Typo in a label key.** For example `traefik.http.routers.app.rul=...`. Traefik cannot decode the labels and skips the container; the log has an error naming the container and the unknown field (search for `field not found`). A typo in a label **value** (rule syntax, wrong middleware name) produces a router with an error instead.
5. **Conflicting definitions.** Two containers define the same router or service name with different settings. Traefik logs that the router or service is defined multiple times with different configurations, and skips it. Use unique names, or make the labels identical (YAML anchors help, see [usecase 02](../usecases/02-load-balancing/)).
6. **Provider not enabled or cannot reach Docker.** No `--providers.docker=true`, or the socket is not mounted or not readable. See [Docker socket permission](#docker-socket-permission-denied).
7. **Container exposes no port.** If an image has no `EXPOSE` and you set no `loadbalancer.server.port` label, Traefik cannot build a server URL and logs an error saying the port is missing. Add the label.

Debug flow:

```sh
docker compose ps                                                   # is it running and healthy?
docker inspect <container> --format '{{json .Config.Labels}}' | jq  # what labels does it really have?
docker compose logs traefik | grep -i <container-or-router-name>    # what did Traefik say about it?
```

---

## `502 Bad Gateway`

```
$ curl -i -H 'Host: app.localhost' http://localhost:8080/
HTTP/1.1 502 Bad Gateway
...
Bad Gateway
```

**Cause:** A router matched and Traefik tried to forward the request, but connecting to the backend failed immediately, or the backend closed the connection without a valid response. With `--log.level=DEBUG` Traefik logs the underlying Go error, which usually contains one of:

```
dial tcp 172.18.0.3:80: connect: connection refused
```

The address in that error is the one to check. Most common reasons:

1. **Wrong port.** The app listens on 3000 but Traefik connects to 80. Traefik picks the port from the container's exposed ports: one port is used as is, several means the **lowest** one. Ports exposed by the image's `EXPOSE` count too. Fix: `traefik.http.services.<name>.loadbalancer.server.port=3000`. Practice: [Lab 02](../labs/02-wrong-port/).
2. **App listens on `127.0.0.1`** inside its container. Traefik connects from another container, so it must listen on `0.0.0.0`.
3. **App crashed or is still starting.** `docker compose ps`, `docker compose logs <app>`.
4. **HTTPS backend, HTTP connection.** If the backend itself only speaks TLS, set `loadbalancer.server.scheme=https` (and a `serversTransport` if its certificate is self-signed).

Check which URL Traefik uses:

```sh
curl -s localhost:8081/api/http/services/<name>@docker | jq '.loadBalancer.servers, .serverStatus'
docker compose exec traefik wget -qO- http://<app>:<port>/      # test from inside Traefik's container
```

---

## `504 Gateway Timeout`

```
HTTP/1.1 504 Gateway Timeout
...
Gateway Timeout
```

**Cause:** Traefik did not get a connection or a response in time. Two very different situations:

1. **Traefik cannot reach the container's network at all.** The connection attempt hangs until the dial timeout (default `30s`) and then fails. Classic cause: the backend is attached to several Docker networks, or to a network Traefik is not on, and Traefik picked an IP it cannot route to.

   Fix: put Traefik and the backend on a shared network, and tell Traefik which one to use:

   ```yaml
   labels:
     - "traefik.docker.network=proxy"   # per container
   ```

   or `--providers.docker.network=proxy` for all containers. Compose prefixes network names with the project name (`myproject_proxy`) unless the network is declared with an explicit `name:`. Use the real name shown by `docker network ls`.

2. **Backend is slow.** By default Traefik waits indefinitely for response headers once connected, so you only see a 504 from slowness if you configured `forwardingTimeouts.responseHeaderTimeout` in a `serversTransport`, or if the client side gave up first. Find out why the backend is slow before raising timeouts.

The `30s` hang before the error is the giveaway for case 1. Test reachability from Traefik's container:

```sh
docker compose exec traefik wget -T 3 -qO- http://<container-ip>:<port>/
```

---

## Docker socket permission denied

**Symptom:** Traefik starts, but no Docker routers ever appear, and the log repeats a provider error that ends with something like:

```
dial unix /var/run/docker.sock: connect: permission denied
```

(The prefix of the message differs between versions; the `connect: permission denied` part comes from the operating system and is stable.)

**Causes and fixes:**

1. **Traefik runs as a non-root user** (you set `user:` in compose, or a hardened image). That user cannot open a socket owned by `root:docker` with mode `660`. Either run Traefik as root inside the container (the default), add it to the socket's group with `group_add: ["<gid of docker group>"]` (get the GID with `stat -c %g /var/run/docker.sock`), or use a socket proxy.
2. **SELinux** (Fedora, RHEL) blocks container access to the socket. Running with `security_opt: ["label=disable"]` on the Traefik service allows it. Understand what that disables before using it outside a lab.
3. **Rootless Docker or Docker Desktop** use a different socket path. Mount the real one, e.g. `$XDG_RUNTIME_DIR/docker.sock:/var/run/docker.sock:ro` for rootless Docker.

Related: if the error instead says the socket does not exist, or `connection refused`, the mount is wrong or the daemon is not running. If it says the **client version is too old**, your Traefik release predates a Docker Engine API change: upgrade Traefik (see [install](01-install.md)).

Remember that fixing socket access gives Traefik root-equivalent power over the host. See [the Docker socket warning](02-core-concepts.md#the-docker-socket-warning).

---

## Backend sees the wrong path

**Symptom:** A router with `` PathPrefix(`/api`) `` forwards to the app, the app answers `404` (its own 404 page, not Traefik's `404 page not found`).

**Cause:** Traefik forwards the path **unchanged** by default. `/api/users` arrives at the app as `/api/users`, but the app's route is `/users`. Unlike Nginx's `proxy_pass http://app/;`, there is no "trailing slash" shortcut: removing a prefix is always an explicit middleware.

**Fix:** Define a `stripPrefix` middleware **and** attach it to the router:

```yaml
- "traefik.http.middlewares.strip-api.stripprefix.prefixes=/api"
- "traefik.http.routers.api.middlewares=strip-api"
```

Defining the middleware alone does nothing. Practice: [Lab 03](../labs/03-prefix-not-stripped/).

---

## HTTPS: browser shows "TRAEFIK DEFAULT CERT"

**Cause:** Traefik could not find a certificate for the requested host name, so it served its built-in self-signed default certificate. Common reasons: the router has `tls=true` but no `certresolver` and no certificate in the file provider; Let's Encrypt has not issued the certificate yet (or failed: check the log for `acme` errors); or the client asked for a host name not covered by any certificate.

**Fix:** Check the log for ACME errors. With Let's Encrypt, make sure DNS points at the server and port 80 (HTTP challenge) or 443 (TLS challenge) is reachable from the internet. Test against the staging CA first to avoid rate limits (see [usecase 04](../usecases/04-tls/#real-certificates-production)).

---

## Config change has no effect

**Causes, in order of likelihood:**

1. **Labels changed but the container was only restarted.** Run `docker compose up -d <service>`.
2. **Static option put in dynamic config, or the reverse.** Routers in `traefik.yml` are ignored; entrypoints in a file provider file are ignored. See [static vs dynamic](02-core-concepts.md#static-vs-dynamic-configuration).
3. **Static change without restart.** Static config is only read at startup.
4. **Both a `traefik.yml` and CLI flags.** If Traefik finds a config file, it ignores the flags. See [config anatomy](03-config-anatomy.md#static-configuration).
5. **Single-file bind mount** for the file provider, edited with an editor that replaces the file. Mount a directory instead.
6. **Another router wins.** Check priorities in `/api/http/routers`. Remember default priority is the rule length.
7. **Browser cache**, especially for permanent redirects. Test with `curl`.
