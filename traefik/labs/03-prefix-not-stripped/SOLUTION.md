# Solution — Lab 03

## Root cause

The `users-strip` middleware is **defined** but not **attached** to any router.

```yaml
- "traefik.http.middlewares.users-strip.stripprefix.prefixes=/users-api"   # defines it
# ...but no traefik.http.routers.users.middlewares=... label uses it
```

Traefik creates the middleware (so it is listed in the dashboard, which is what misled the developer) but applies it to nothing. The `users` router forwards the request path unchanged, as Traefik always does, so the backend receives `/users-api/users/42` and has no route for it.

The API shows the gap directly:

```sh
curl -s localhost:8081/api/http/middlewares | jq '.[] | {name, usedBy}'
```

```json
{ "name": "users-strip@docker", "usedBy": null }
```

and the router has no `middlewares` field.

## Fix

```diff
     labels:
       - "traefik.enable=true"
       - "traefik.http.routers.users.rule=Host(`localhost`) && PathPrefix(`/users-api`)"
       - "traefik.http.routers.users.entrypoints=web"
+      - "traefik.http.routers.users.middlewares=users-strip"
       - "traefik.http.middlewares.users-strip.stripprefix.prefixes=/users-api"
       - "traefik.http.services.users-api.loadbalancer.server.port=80"
```

```sh
docker compose up -d
./verify.sh
```

`stripPrefix` removes `/users-api` from the start of the path (if the result is empty, the backend gets `/`), keeps the query string, and adds `X-Forwarded-Prefix: /users-api` so the app can still build public URLs.

The middleware name is referenced without a suffix because the router and the middleware are both defined by the Docker provider. A middleware from a file provider file would need `users-strip@file`.

## Lesson

- Middlewares have two steps: define (`traefik.http.middlewares.<name>.<type>...`) and attach (`traefik.http.routers.<router>.middlewares=<name>`). A defined-but-unused middleware does nothing and produces no warning.
- Traefik never changes the path on its own. Unlike Nginx's `proxy_pass http://app/;`, there is no implicit prefix replacement.
- `PathPrefix` and `stripPrefix` are plain string prefixes: this router also matches `/users-apiv2/x` and forwards it as `/v2/x`. If that matters, use `` PathPrefix(`/users-api/`) || Path(`/users-api`) ``.
- A typo in the attached name (`users-stirp`) is a different failure: the router gets an error (`middleware "users-stirp@docker" does not exist`) and is disabled, so every request returns `404 page not found`.
