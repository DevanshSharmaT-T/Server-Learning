# Config Anatomy

## A minimal complete config

This is a full `/etc/nginx/nginx.conf`. Every usecase in this repo only replaces the `server` part (via `conf.d/default.conf`); the rest comes from the image.

```nginx
user  nginx;                     # workers run as this user
worker_processes  auto;          # one worker per CPU core

error_log  /var/log/nginx/error.log  warn;

events {
    worker_connections  1024;    # max open connections per worker
}

http {
    include       /etc/nginx/mime.types;   # file extension -> Content-Type
    default_type  application/octet-stream;

    access_log  /var/log/nginx/access.log;
    sendfile    on;              # kernel copies files directly to the socket
    keepalive_timeout  65;

    include /etc/nginx/conf.d/*.conf;      # your sites live here

    # what conf.d/default.conf typically contains:
    server {
        listen       80;
        server_name  localhost;

        root   /usr/share/nginx/html;
        index  index.html;

        location / {
            try_files $uri $uri/ =404;
        }
    }
}
```

## Contexts (nesting)

```
main                 ← user, worker_processes, error_log
├── events { }       ← connection handling
└── http { }         ← everything HTTP
    ├── upstream { } ← backend groups
    └── server { }   ← one virtual host
        └── location { }  ← one URL pattern
            └── location { }  (nesting allowed, use sparingly)
```

Directives are only valid in certain contexts. `listen` outside `server` is an error. The [directive index](https://nginx.org/en/docs/dirindex.html) lists the allowed context for each one.

**Inheritance:** a directive set in an outer context applies to inner ones unless the inner one sets it again. Exception to remember: array-like directives such as `add_header` and `proxy_set_header` are **replaced, not merged**. If a `location` has one `add_header`, all `add_header` lines from the `server` level are dropped for that location.

## Syntax rules

- Every simple directive ends with `;`
- Blocks use `{ }` with no `;` after `}`
- Comments start with `#`
- Variables start with `$`: `$host`, `$uri`, `$remote_addr`
- Strings with spaces need quotes: `add_header X-Note "hello world";`

## How Nginx picks a `server` block

1. Match `listen` (IP and port).
2. Among those, match the `Host` header against `server_name`:
   exact name, then leading wildcard `*.example.com`, then trailing wildcard `mail.*`, then regex `~^www\d+\.`.
3. No match: the `default_server` for that port, or the first `server` block defined for it.

## How Nginx picks a `location` block

This is the most misunderstood part of Nginx.

| Modifier | Example | Type |
| --- | --- | --- |
| `=` | `location = /health` | Exact match |
| `^~` | `location ^~ /static/` | Prefix, and stop: skip regex check |
| `~` | `location ~ \.php$` | Regex, case-sensitive |
| `~*` | `location ~* \.(jpg\|png)$` | Regex, case-insensitive |
| (none) | `location /api/` | Prefix |

Algorithm:

1. If an `=` location matches exactly, use it. Done.
2. Find the **longest** matching prefix location. Remember it.
3. If that prefix has `^~`, use it. Done.
4. Check regex locations **in the order they appear in the file**. First match wins.
5. No regex matched: use the prefix remembered in step 2.

Example:

```nginx
location = /           { return 200 "A"; }
location /             { return 200 "B"; }
location /images/      { return 200 "C"; }
location ^~ /static/   { return 200 "D"; }
location ~* \.png$     { return 200 "E"; }
```

| Request | Result | Why |
| --- | --- | --- |
| `/` | A | Exact match |
| `/about` | B | Only prefix `/` matches, no regex |
| `/images/cat.jpg` | C | Longest prefix, no regex matches `.jpg` |
| `/images/cat.png` | E | Regex beats normal prefix |
| `/static/logo.png` | D | `^~` stops before regex check |

## `root` vs `alias`

```nginx
location /img/ {
    root /data;          # /img/a.png -> /data/img/a.png   (path appended)
}
location /img/ {
    alias /data/pics/;   # /img/a.png -> /data/pics/a.png  (location part replaced)
}
```

With `alias`, keep trailing slashes consistent on both sides.

## `try_files`

```nginx
try_files $uri $uri/ /index.html;
```

Try each in order, serve the first that exists. The last argument is the fallback: a URI (internal redirect) or `=404`. `/index.html` as fallback is the standard setup for single-page apps (React, Vue).

## Common directives

| Directive | Context | Purpose | Example |
| --- | --- | --- | --- |
| `listen` | server | Port / IP to accept on | `listen 80;` |
| `server_name` | server | Host names this block answers | `server_name example.com www.example.com;` |
| `root` | http, server, location | Base folder for files | `root /var/www/site;` |
| `index` | http, server, location | File for directory requests | `index index.html;` |
| `try_files` | server, location | Fallback chain | `try_files $uri =404;` |
| `return` | server, location | Respond or redirect immediately | `return 301 https://$host$request_uri;` |
| `proxy_pass` | location | Forward to backend | `proxy_pass http://app:3000;` |
| `proxy_set_header` | http, server, location | Header sent to backend | `proxy_set_header Host $host;` |
| `add_header` | http, server, location | Header sent to client | `add_header X-Frame-Options DENY;` |
| `error_page` | http, server, location | Custom error page | `error_page 404 /404.html;` |
| `client_max_body_size` | http, server, location | Max upload size | `client_max_body_size 20m;` |
| `include` | any | Pull in another file | `include snippets/ssl.conf;` |

## Validate config

Always test before reloading:

```sh
nginx -t                                   # native
docker compose exec nginx nginx -t         # in this repo
```

```
nginx: the configuration file /etc/nginx/nginx.conf syntax is ok
nginx: configuration file /etc/nginx/nginx.conf test is successful
```

`nginx -T` tests and prints the full merged config, including every `include`d file.
