# Solution — Lab 03

## Root cause

Two problems, the second hidden behind the first.

1. **`localhost` inside a container is that container.**

   ```
   $ docker compose logs web
   web-1  | ERROR calling http://localhost:5000/: <urlopen error [Errno 111] Connection refused>
   ```

   `API_URL: http://localhost:5000/` sends the request to the `web` container's own loopback interface, where nothing listens on 5000. On the developer's laptop the API was a process on the same machine, so `localhost` was right there. In Docker every container has its own network namespace and its own `localhost`.

   The "it works from my machine" test passed because `api` publishes `5000:5000` on the **host**. Your host's `localhost:5000` is forwarded to the API container; the web container's `localhost:5000` is not.

2. **The two services share no network.** After changing the URL to `http://api:5000/`, the error changes to a name resolution failure, something like:

   ```
   web-1  | ERROR calling http://api:5000/: <urlopen error [Errno -2] Name does not resolve>
   ```

   (`Name does not resolve` is the wording of Alpine's musl libc; Debian-based images say `Name or service not known`.) `web` is only on `frontend`, `api` is only on `backend`. Docker's DNS answers a service name only for containers that share a network with it, so from `web`, `api` does not exist.

## Fix

```diff
 # docker-compose.yml
   web:
     build: ./web
     image: learn-docker/lab03-web
     ports:
       - "8080:8000"
     environment:
-      # Worked on the developer's laptop, where the API ran directly on the host.
-      API_URL: http://localhost:5000/
+      # Service name + the port the API listens on inside its container.
+      API_URL: http://api:5000/
     networks:
       - frontend
+      - backend

   api:
     image: traefik/whoami
     hostname: api
     command: ["--port", "5000"]
-    ports:
-      - "5000:5000"
     networks:
       - backend
```

```sh
docker compose up -d
./verify.sh
```

Removing the API's `ports:` is not required to pass, but it is the right call: web reaches `api:5000` over the `backend` network without it, and an internal API should not be reachable from outside. Attaching `api` to `frontend` instead of `web` to `backend` would also pass; connecting the consumer to the provider's private network is the usual pattern (an app joins the database's network, not the other way round).

## Lesson

- `localhost` in a container means "this container". To reach another container, use its **service name** and its **container** port (not the published host port).
- Published ports (`ports:`) are for traffic from outside Docker. "It works with `curl localhost:5000` on my host" proves nothing about container-to-container traffic.
- Service names resolve only between containers on a **shared network**. Separate networks are an isolation feature; connect exactly the services that need to talk.
- Read the error text: "Connection refused" means the name resolved but nothing listened at that address and port; "Name does not resolve" / "Name or service not known" means DNS could not find the name at all.
- Make addresses configurable through environment variables, as this app does, so the same image works on a laptop and in Compose.
