# Solution — Lab 03

## Root cause

Two problems.

1. **Path.** `proxy_pass http://users-api;` has no URI part, so Nginx forwards the original path unchanged: the backend receives `/users-api/users/42`, which it has no route for.
2. **Host.** Without `proxy_set_header Host`, Nginx sends `Host: users-api` (taken from `proxy_pass`). The API builds absolute links from `Host`, so links point to `http://users-api/...`, which only exists inside Docker.

## Fix

```diff
     location /users-api/ {
-        proxy_pass http://users-api;
+        proxy_pass http://users-api/;
+        proxy_set_header Host $host;
         proxy_set_header X-Real-IP $remote_addr;
     }
```

```sh
docker compose exec nginx nginx -t && docker compose exec nginx nginx -s reload
./verify.sh
```

With a URI part (`/`) in `proxy_pass`, the part of the request matched by `location` (`/users-api/`) is replaced by that URI. The query string is passed through either way.

## Lesson

- `proxy_pass` with any path replaces the matched `location` prefix. Without a path, the request URI is passed unchanged.
- Keep slashes consistent: `location /users-api/` with `proxy_pass http://x/;`. Mixing `location /users-api` with `proxy_pass http://x/;` turns `/users-api/42` into `//42`.
- Always forward `Host` (or `X-Forwarded-Host`) to apps that build URLs.
