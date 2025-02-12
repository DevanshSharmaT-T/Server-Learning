# Troubleshooting

First steps, always:

```sh
nginx -t                       # is the config valid?
docker compose logs nginx      # or: tail /var/log/nginx/error.log
curl -v http://localhost:8080  # what exactly comes back?
```

---

## `nginx: [emerg] invalid number of arguments in "root" directive`

**Cause:** Missing `;` on the line. Nginx keeps reading the next line as more arguments to the same directive.

```nginx
root /usr/share/nginx/html     # <- no semicolon
index index.html;              # read as: root /usr/share/nginx/html index index.html;
```

**Fix:** Add the `;`. The line number in the error often points to the line **after** the real mistake.

---

## `nginx: [emerg] unexpected "}"` / `unexpected end of file, expecting "}"`

**Cause:** Unbalanced braces, or a missing `;` right before `}`.

**Fix:** Check the line given and the block above it. An editor with Nginx syntax highlighting helps.

---

## `nginx: [emerg] host not found in upstream "app"`

**Cause:** At startup Nginx resolves every host name in `proxy_pass` and `upstream`. The name `app` does not resolve: typo, the container is not on the same Docker network, or the service is not defined.

**Fix:** Check the service name in `docker-compose.yml` matches. In Docker Compose, services in the same file share a network by default.

---

## `bind() to 0.0.0.0:80 failed (98: Address already in use)`

**Cause:** Another process holds the port: another Nginx, Apache, or a container.

**Fix:**

```sh
sudo ss -ltnp | grep ':80 '
```

Stop that process, or map a different host port (`"8081:80"` in compose).

---

## `502 Bad Gateway`

Error log shows one of:

```
connect() failed (111: Connection refused) while connecting to upstream
no live upstreams while connecting to upstream
upstream prematurely closed connection while reading response header from upstream
```

**Cause:** Nginx reached the network but the backend did not answer properly: it is down, crashed, listening on a different port, or listening only on `127.0.0.1` inside its own container.

**Fix:**

1. Is the backend running? `docker compose ps`
2. Is the port in `proxy_pass` the port the app listens on **inside** its container (not the host-mapped port)?
3. Does the app listen on `0.0.0.0`, not `127.0.0.1`?
4. Test from inside the Nginx container: `docker compose exec nginx wget -qO- http://app:3000/`

Practice: [Lab 02](../labs/02-bad-gateway/).

---

## `504 Gateway Time-out`

```
upstream timed out (110: Connection timed out) while reading response header from upstream
```

**Cause:** Backend accepted the connection but took longer than `proxy_read_timeout` (default `60s`) to respond.

**Fix:** Find why the backend is slow first. Raise the timeout only for endpoints that are legitimately slow:

```nginx
location /reports/ {
    proxy_read_timeout 300s;
    proxy_pass http://app;
}
```

---

## `403 Forbidden`

Error log shows one of:

```
directory index of "/usr/share/nginx/html/" is forbidden
open() "/usr/share/nginx/html/index.html" failed (13: Permission denied)
```

**Cause:** First: request is for a directory with no `index` file and `autoindex` is off. Second: the worker user cannot read the file or traverse a parent directory.

**Fix:** Add the index file, or fix permissions. Every parent directory needs `x` for the worker user:

```sh
namei -l /usr/share/nginx/html/index.html
```

---

## `413 Request Entity Too Large`

**Cause:** Upload is larger than `client_max_body_size` (default `1m`).

**Fix:**

```nginx
client_max_body_size 50m;
```

---

## `could not build server_names_hash, you should increase server_names_hash_bucket_size: 32`

**Cause:** A long `server_name` or many names.

**Fix:** In the `http` block:

```nginx
server_names_hash_bucket_size 64;
```

---

## Config change has no effect

**Causes, in order of likelihood:**

1. You did not reload. `nginx -s reload`
2. You edited a file that is not included. Check with `nginx -T | grep <something-you-added>`
3. A different `server` or `location` block is matching. See [config anatomy](03-config-anatomy.md#how-nginx-picks-a-location-block).
4. Browser cache, especially for `301` redirects. Test with `curl`, not the browser.

---

## Backend sees the wrong path

**Cause:** `proxy_pass` with or without a URI part behaves differently.

```nginx
location /api/ {
    proxy_pass http://app;     # /api/users -> app receives /api/users
}
location /api/ {
    proxy_pass http://app/;    # /api/users -> app receives /users
}
```

If `proxy_pass` has any path (even just `/`), the part matched by `location` is replaced with it.

Practice: [Lab 03](../labs/03-wrong-path/).
