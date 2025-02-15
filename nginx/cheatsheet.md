# Nginx Cheatsheet

## Commands

| Command | What it does |
| --- | --- |
| `nginx -t` | Test config syntax |
| `nginx -T` | Test and print full merged config |
| `nginx -s reload` | Reload config without dropping connections |
| `nginx -s quit` | Graceful shutdown |
| `nginx -s stop` | Fast shutdown |
| `nginx -s reopen` | Reopen log files (after log rotation) |
| `nginx -v` / `nginx -V` | Version / version + build options |
| `systemctl reload nginx` | Reload via systemd |
| `docker compose exec nginx nginx -t` | Test config in this repo |
| `docker compose run --rm nginx nginx -t` | Test config when the container keeps crashing |
| `docker compose logs -f nginx` | Follow access + error logs |

## Debugging with curl

| Command | Shows |
| --- | --- |
| `curl -I URL` | Response headers only |
| `curl -i URL` | Headers + body |
| `curl -v URL` | Full request/response, TLS handshake |
| `curl -H 'Host: example.com' http://localhost` | Test a `server_name` without DNS |
| `curl --resolve example.com:443:127.0.0.1 https://example.com` | Test HTTPS for a domain locally |
| `curl -w '%{http_code} %{time_total}\n' -o /dev/null -s URL` | Status + total time |

## Snippets

### Static site

```nginx
server {
    listen 80;
    server_name example.com;
    root /var/www/example;
    index index.html;
    location / { try_files $uri $uri/ =404; }
}
```

### Single-page app (React, Vue, Angular)

```nginx
location / { try_files $uri $uri/ /index.html; }
```

### Reverse proxy

```nginx
location / {
    proxy_pass http://127.0.0.1:3000;
    proxy_set_header Host              $host;
    proxy_set_header X-Real-IP         $remote_addr;
    proxy_set_header X-Forwarded-For   $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
}
```

### Strip path prefix

```nginx
location /api/ { proxy_pass http://app:3000/; }   # /api/x -> /x
```

### Load balancing

```nginx
upstream app {
    zone app 64k;
    least_conn;
    server 10.0.0.1:3000 max_fails=3 fail_timeout=30s;
    server 10.0.0.2:3000;
    server 10.0.0.3:3000 backup;
    keepalive 16;
}
location / {
    proxy_pass http://app;
    proxy_http_version 1.1;
    proxy_set_header Connection "";
}
```

### HTTP to HTTPS redirect

```nginx
server {
    listen 80;
    server_name example.com;
    return 301 https://$host$request_uri;
}
```

### HTTPS

```nginx
server {
    listen 443 ssl;
    http2 on;
    server_name example.com;
    ssl_certificate     /etc/letsencrypt/live/example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/example.com/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_session_cache shared:SSL:10m;
    add_header Strict-Transport-Security "max-age=31536000" always;
}
```

### Redirect www to apex

```nginx
server {
    listen 80;
    server_name www.example.com;
    return 301 $scheme://example.com$request_uri;
}
```

### Health check

```nginx
location = /healthz { access_log off; return 200 "ok\n"; }
```

### Block a path

```nginx
location ~ /\.(git|env) { deny all; }
```

### Upload size

```nginx
client_max_body_size 50m;
```

### Restrict by IP

```nginx
location /admin/ {
    allow 10.0.0.0/8;
    deny all;
}
```

## Location matching order

1. `=` exact match: use it.
2. Longest prefix match. If it has `^~`: use it.
3. Regex (`~`, `~*`) in file order: first match wins.
4. Else: the longest prefix from step 2.

## Useful variables

| Variable | Value |
| --- | --- |
| `$host` | Host from request (no port), or `server_name` |
| `$http_host` | `Host` header as sent (with port) |
| `$uri` | Normalized path, no query string |
| `$request_uri` | Original path + query string |
| `$args` | Query string |
| `$remote_addr` | Client IP (or previous proxy's IP) |
| `$scheme` | `http` or `https` |
| `$request_time` | Seconds spent on request |
| `$upstream_addr` | Backend that served the request |
| `$upstream_response_time` | Seconds the backend took |
| `$http_<name>` | Any request header, e.g. `$http_user_agent` |

## Status codes you will see

| Code | From Nginx usually means |
| --- | --- |
| `301` / `302` | Your `return` redirect |
| `403` | Permissions, `deny`, or directory without index |
| `404` | File not under `root`, or wrong `location` matched |
| `413` | Body larger than `client_max_body_size` |
| `499` | Client closed connection before response (Nginx-specific, logs only) |
| `502` | Backend refused, crashed, or sent an invalid response |
| `503` | Backends all down, or rate limit hit (`limit_req`) |
| `504` | Backend too slow (`proxy_read_timeout`) |
