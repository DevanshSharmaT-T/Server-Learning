# Solution — Lab 01

## Root cause

Two typos.

1. First error:

   ```
   nginx: [emerg] unknown directive "lisen" in /etc/nginx/conf.d/default.conf:2
   ```

   `lisen` is misspelled.

2. After fixing that:

   ```
   nginx: [emerg] invalid number of arguments in "root" directive in /etc/nginx/conf.d/default.conf:6
   ```

   Line 5 has no `;`, so Nginx reads `root /usr/share/nginx/html index index.html;` as one directive with three arguments. `root` takes exactly one. The error reports line 6, where the directive ended.

## Fix

```diff
 server {
-    lisen 80;
+    listen 80;
     server_name localhost;

-    root /usr/share/nginx/html
+    root /usr/share/nginx/html;
     index index.html;
```

```sh
docker compose run --rm nginx nginx -t
docker compose up -d
./verify.sh
```

## Lesson

- Run `nginx -t` before every reload or deploy. In CI, run it against every config change.
- Nginx reports one error at a time. Fix, test, repeat.
- A missing `;` makes the next line part of the current directive. Look one line **above** the reported line.
