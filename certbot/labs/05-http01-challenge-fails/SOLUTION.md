# Solution — Lab 05

## Root cause

```nginx
location /.well-known/acme-challenge/ {
    root /var/www/acme/.well-known/acme-challenge;
}
```

`root` maps a request to **directory + full URI**. A request for `/.well-known/acme-challenge/<token>` is served from:

```
/var/www/acme/.well-known/acme-challenge/.well-known/acme-challenge/<token>
```

Certbot wrote the file to `/var/www/acme/.well-known/acme-challenge/<token>` (`-w` + `/.well-known/acme-challenge/`). Nginx answers 404, Pebble reports the challenge as failed, and Certbot exits without a certificate. The error log shows the doubled path:

```
# tail -1 /var/log/nginx/error.log
... open() "/var/www/acme/.well-known/acme-challenge/.well-known/acme-challenge/test" failed (2: No such file or directory) ...
```

## Fix

Either give `root` the webroot itself:

```diff
 # nginx/acme.conf
     location /.well-known/acme-challenge/ {
-        root /var/www/acme/.well-known/acme-challenge;
+        root /var/www/acme;
         default_type text/plain;
     }
```

or keep the long path with `alias`, which replaces the matched `location` prefix (both need the trailing slash):

```nginx
location /.well-known/acme-challenge/ {
    alias /var/www/acme/.well-known/acme-challenge/;
}
```

```sh
docker compose up -d --build
./verify.sh
```

## Lesson

- Before blaming the CA, request a test file through the same URL the CA uses. 404 is almost always a path problem; a timeout is a firewall or DNS problem.
- **`root` appends, `alias` replaces.** The classic mistake, in both directions.
- A failed validation counts against Let's Encrypt's rate limits (failed validations per account and host name per hour). Fix with `--dry-run` against staging, not by retrying production in a loop.
- Other common HTTP-01 failures: a redirect that drops the path, a catch-all `location /` returning 403, port 80 closed in a firewall, an AAAA record pointing at a host that does not serve the file over IPv6.
