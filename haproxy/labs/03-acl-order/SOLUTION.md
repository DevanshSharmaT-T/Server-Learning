# Solution — Lab 03

## Root cause

Two separate bugs.

### 1. `use_backend` order

HAProxy evaluates `use_backend` rules **top to bottom and stops at the first match**. It does not look for the "most specific" rule.

```haproxy
use_backend api   if is_api          # path_beg /api/
use_backend admin if is_admin_api    # path_beg /api/admin/
```

`/api/admin/users` starts with `/api/`, so the first rule matches and the request goes to `api`. The second rule can never match anything the first one did not already take. It is dead code.

The same applies to the host rule: placed after the `/api/` rule, `admin.localhost:8080/api/users` is taken by `api`.

### 2. `Host` header includes the port

```haproxy
acl is_admin_host hdr(host) -i admin.localhost
```

`hdr(host)` is the raw header. A client on port 8080 sends `Host: admin.localhost:8080` (browsers and curl omit only the default ports 80 and 443). `admin.localhost:8080` is not equal to `admin.localhost`, so the ACL is false and the request falls through to `web`.

## Fix

```diff
     acl is_api        path_beg /api/
     acl is_admin_api  path_beg /api/admin/
-    acl is_admin_host hdr(host) -i admin.localhost
+    acl is_admin_host hdr(host),field(1,:) -i admin.localhost

     # Shows which backend answered. Debugging aid.
     http-response set-header X-Backend %[be_name]

-    use_backend api   if is_api
-    use_backend admin if is_admin_api
-    use_backend admin if is_admin_host
+    use_backend admin if is_admin_host || is_admin_api
+    use_backend api   if is_api
     default_backend web
```

- `,field(1,:)` is a converter: split the value on `:` and keep field 1. It works with and without a port.
- Admin rules go first because they are the most specific. `||` combines both admin conditions in one rule; two separate `use_backend admin` lines above the `api` line work just as well.

```sh
docker compose exec haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg
docker compose restart haproxy
./verify.sh
```

`/apidocs` already went to `web` because `is_api` uses `path_beg /api/` with the trailing slash. With `path_beg /api` it would have gone to `api`.

## Lesson

- `use_backend`: first match wins. Order rules from most specific to most general, then `default_backend`.
- When reviewing a routing config, walk a few real requests through the rules by hand, in order. "Each rule looks right" is not enough.
- Match the `Host` header without the port (`hdr(host),field(1,:)`), or test on the exact port clients use. A rule that works on port 80 can silently fail on 8080.
- A response header with `%[be_name]` (or `%[be_name]/%[srv_name]`) and the backend/server field in the logs make routing bugs visible in seconds.
