# Solution — Lab 01

## Root cause

Two mistakes, found in two passes.

1. First run. The alert line contains:

   ```
   parsing [/usr/local/etc/haproxy/haproxy.cfg:5] : unknown proxy mode 'htpp'.
   ```

   followed by `Fatal errors found in configuration.` (the exact prefix before `parsing`, with the process ID, varies between versions).

   `mode` only accepts `http` or `tcp` (and `log` in recent versions). `htpp` is a typo. This is a **parse** error: HAProxy could not understand the line at all.

2. After fixing that, the check fails again with:

   ```
   unable to find required default_backend: 'app'.
   ```

   The frontend sends traffic to a backend named `app`, but the backend section is called `apps`. HAProxy only checks references like this after the whole file parsed successfully, which is why this error did not appear in the first run.

## Fix

```diff
 defaults
-    mode htpp
+    mode http
     log global
```

```diff
-backend apps
+backend app
     server app1 app:80 check
```

(Changing `default_backend app` to `default_backend apps` works too. Pick one name and use it everywhere.)

```sh
docker compose run --rm haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg
docker compose up -d
./verify.sh
```

The check prints `Configuration file is valid` when the config is good.

## Lesson

- Run `haproxy -c -f <file>` before every reload or deploy. In CI, run it against every config change.
- Read `[ALERT]` lines first; they are errors. `[WARNING]` lines do not stop HAProxy but are usually worth fixing.
- HAProxy reports parse errors line by line, then checks references (`default_backend`, `use_backend`, ACL names, certificate files) in a second stage. Fix, check, repeat until it says the file is valid.
- Unlike Nginx, there are no semicolons or braces to forget. Most HAProxy config errors are misspelled keywords, bad values, or names that do not match.
