# Solution — Lab 02

## Root cause

Error log:

```
connect() failed (111: Connection refused) while connecting to upstream, client: 172.18.0.1, server: localhost, request: "GET / HTTP/1.1", upstream: "http://172.18.0.2:80/", host: "localhost:8080"
```

`upstream: "http://172.18.0.2:80/"`: Nginx connects to port 80 (the default when `proxy_pass` has no port). The app listens on `5000`. Nothing listens on 80 in the app container, so the connection is refused and Nginx returns 502.

The "works on 5000" test passed because `ports: "5000:5000"` publishes the app on the host, which also bypasses Nginx entirely.

## Fix

```diff
 # nginx.conf
     location / {
-        proxy_pass http://app;
+        proxy_pass http://app:5000;
```

```diff
 # docker-compose.yml
   app:
     image: traefik/whoami
     hostname: app
     command: ["--port", "5000"]
-    ports:
-      - "5000:5000"
```

```sh
docker compose up -d
./verify.sh
```

`up -d` recreates the app without the published port and recreates Nginx if needed. Config is read fresh on container start.

## Lesson

- 502 means Nginx could not get a valid response from the backend. The error log always says which address it tried.
- `proxy_pass` uses the port the app listens on **inside** its container, never the host-mapped port.
- Backends behind a proxy should not have `ports:`. The proxy is the only public entry point.
