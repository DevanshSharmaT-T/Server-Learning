# Solution — Lab 01

## Root cause

Traefik runs with `--providers.docker.exposedbydefault=false`. With that setting the Docker provider skips every container that does not carry the label `traefik.enable=true`, no matter what other `traefik.*` labels it has.

`shop` has a router rule, an entrypoint and a service port, but no `traefik.enable=true`. Traefik never reads those labels, creates no router, and answers `404 page not found` itself because nothing matches `Host: shop.localhost`. Nothing is logged at the default level: from Traefik's point of view, ignoring the container is the intended behavior.

The dashboard shows the clue: no `shop@docker` router exists at all. (A router that exists but has a wrong rule or a broken reference looks different: it is listed, sometimes in red.)

## Fix

```diff
   shop:
     image: traefik/whoami
     hostname: shop
     labels:
+      - "traefik.enable=true"
       - "traefik.http.routers.shop.rule=Host(`shop.localhost`)"
       - "traefik.http.routers.shop.entrypoints=web"
       - "traefik.http.services.shop.loadbalancer.server.port=80"
```

```sh
docker compose up -d      # recreates shop with the new label; Traefik is not restarted
./verify.sh
```

Traefik notices the recreated container within a couple of seconds.

The tempting wrong fix is to remove `--providers.docker.exposedbydefault=false`. `shop` then works, but `adminer` also gets a router (with a generated rule like `` Host(`adminer-01-service-not-found`) ``), and anything started on this Docker host in the future is published automatically. That is why the verify script checks both.

## Lesson

- With `exposedByDefault=false` (recommended), every routed container needs `traefik.enable=true`. Without it, all its other labels are ignored silently.
- `404 page not found` (plain text) means no router matched. First check whether the router **exists** (dashboard or `/api/http/routers`), then whether its rule matches.
- Label changes need `docker compose up -d`, which recreates the container. Traefik picks them up live.
