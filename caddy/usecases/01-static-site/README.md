# 01 — Static Site

**Level:** 🟢 Beginner · **Time:** ~10 min

## Goal

Serve a small HTML/CSS website with gzip compression, browser caching for assets, and a custom 404 page.

## Diagram

```
browser ──GET /about.html──> Caddy ──reads──> ./site/about.html  (mounted at /srv)
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | Starts Caddy, mounts the Caddyfile, the site, and the data/config volumes |
| `Caddyfile` | Site config, mounted as `/etc/caddy/Caddyfile` |
| `site/` | The website, mounted as `/srv` |
| `verify.sh` | Checks it works |

## Run

```sh
docker compose up -d
```

Open <http://localhost:8080>.

## Walkthrough

### The site address

```caddy
:80 {
```

A site address that is only a port means: listen on port 80, answer for any host name. Because there is no host name, Caddy has nothing to get a certificate for, so automatic HTTPS stays off. If you wrote `localhost {` instead, Caddy would switch to HTTPS. That is [usecase 04](../04-automatic-https/).

Compose maps host port 8080 to container port 80.

### `root` and `file_server`

```caddy
root * /srv
file_server
```

`root` sets the folder that the URL path is appended to: `/about.html` reads `/srv/about.html`. The `*` is a matcher meaning "every request".

`root` on its own serves nothing. It only sets where files are. `file_server` is the directive that actually reads and sends them. For a directory request such as `/`, it looks for `index.html`.

Compared with Nginx: `root` + `file_server` is roughly `root` + `try_files $uri $uri/ =404;`. There is no `location /` to write.

### `encode`

```caddy
encode gzip
```

Compresses responses when the client sends `Accept-Encoding: gzip`. By default only compressible content types are encoded (text, JSON, JavaScript, SVG, and similar; not JPEG or ZIP), and responses smaller than 512 bytes are skipped. `encode zstd gzip` would offer zstd first to clients that support it.

The position of `encode` in the file does not matter. Caddy sorts directives into a fixed order, and `encode` always wraps the handlers that produce the response. More on that in [config anatomy](../../docs/03-config-anatomy.md#directive-order-the-file-order-does-not-decide).

### `header`

```caddy
header /css/* Cache-Control "public, max-age=604800"
```

Adds a response header, here only for paths under `/css/`. `604800` seconds is 7 days. `/css/*` is a path matcher: the `*` makes it a prefix match. Without the `*`, `/css/` would only match that exact path.

### Custom error pages

```caddy
error /404.html 404

handle_errors {
	rewrite * /{err.status_code}.html
	file_server
}
```

When `file_server` cannot find a file, it does not write a 404 page itself. It returns an **error** with status 404. If the site has a `handle_errors` block, Caddy runs it to produce the response:

1. `{err.status_code}` is a placeholder: `404` here.
2. `rewrite` changes the path to `/404.html`.
3. `file_server` serves `/srv/404.html`. The response keeps status `404`.

`error /404.html 404` makes direct requests for `/404.html` produce a 404 error too, so the error page is not reachable as a normal page with status 200. It plays the role of Nginx's `internal`.

### Content-Type

You never set `Content-Type`. `file_server` picks it from the file extension: `.css` becomes `text/css; charset=utf-8`, `.html` becomes `text/html; charset=utf-8`.

## Verify

```sh
./verify.sh
```

Inspect headers yourself:

```sh
curl -I http://localhost:8080/css/style.css
curl -s -H 'Accept-Encoding: gzip' -D - -o /dev/null http://localhost:8080/css/style.css
curl -i http://localhost:8080/missing
```

## Gotchas

- Editing files in `site/` takes effect immediately. Editing the `Caddyfile` needs a reload: `docker compose exec -w /etc/caddy caddy caddy reload`.
- A small file (under 512 bytes) is never compressed. If you are testing `encode` and see no `Content-Encoding`, check the file size first.
- `curl -I` sends a `HEAD` request. To check compression, use a real `GET` with `-D -` (dump headers) as above.
- Browsers cache aggressively. Use `curl` or a private window when testing.

## Try next

- Change `file_server` to `file_server browse` and delete `site/index.html` (or rename it). Open <http://localhost:8080> to get a directory listing.
- Make it a single-page app: add `try_files {path} /index.html` and open <http://localhost:8080/any/path>.
- Change `encode gzip` to `encode zstd gzip` and compare `curl -s -H 'Accept-Encoding: zstd' -D - -o /dev/null http://localhost:8080/css/style.css`.
- Add `log` inside the site block, reload, request a few pages, and read `docker compose logs caddy`.

## Clean up

```sh
docker compose down -v
```

`-v` also removes the named volumes `caddy_data` and `caddy_config`.
