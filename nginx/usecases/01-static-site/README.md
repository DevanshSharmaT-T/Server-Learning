# 01 — Static Site

**Level:** 🟢 Beginner · **Time:** ~10 min

## Goal

Serve a small HTML/CSS website with a custom 404 page and browser caching for assets.

## Diagram

```
browser ──GET /about.html──> Nginx ──reads──> ./html/about.html
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | Starts Nginx, mounts config and site |
| `nginx.conf` | Server block, mounted as `/etc/nginx/conf.d/default.conf` |
| `html/` | The website, mounted as `/usr/share/nginx/html` |
| `verify.sh` | Checks it works |

## Run

```sh
docker compose up -d
```

Open <http://localhost:8080>.

## Walkthrough

```nginx
root /usr/share/nginx/html;
index index.html;
```

`root` is the folder that the URL path is appended to. A request for `/about.html` reads `/usr/share/nginx/html/about.html`. A request for `/` is a directory, so Nginx looks for `index.html` inside it.

```nginx
location / {
    try_files $uri $uri/ =404;
}
```

For `/about`: try file `/about`, then directory `/about/` (with its `index.html`), then return 404. Without `try_files`, Nginx still serves files, but this makes the behavior explicit and is the line you will change for single-page apps (`try_files $uri /index.html;`).

```nginx
location /css/ {
    expires 7d;
}
```

Adds `Cache-Control: max-age=604800` and `Expires` headers, so browsers reuse the CSS for 7 days. `root` is inherited from the `server` block, so files are still found.

```nginx
error_page 404 /404.html;
location = /404.html {
    internal;
}
```

Any 404 internally serves `/404.html` (status stays 404). `internal` means a user requesting `/404.html` directly gets a 404 instead of the page with status 200.

### Content-Type

You never set `Content-Type`. The image's main `nginx.conf` includes `mime.types`, which maps `.css` to `text/css`, `.html` to `text/html`, and so on.

## Verify

```sh
./verify.sh
```

Inspect headers yourself:

```sh
curl -I http://localhost:8080/css/style.css
curl -i http://localhost:8080/missing
```

## Gotchas

- Editing `html/` takes effect immediately (files are read on each request). Editing `nginx.conf` needs a reload: `docker compose exec nginx nginx -s reload`.
- `root` inside a `location` is appended to, not replaced: `location /css/ { root /data; }` reads `/data/css/style.css`. Use `alias` to replace.
- Browsers cache aggressively. Use `curl` or a private window when testing.

## Try next

- Add `autoindex on;` inside `location /css/` and open <http://localhost:8080/css/>.
- Make it a single-page app: change `try_files` to `$uri $uri/ /index.html;`, then open <http://localhost:8080/any/path>.
- Add `gzip on; gzip_types text/css;` in the `server` block and compare `curl -H 'Accept-Encoding: gzip' -I` output.

## Clean up

```sh
docker compose down
```
