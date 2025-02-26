# Solution — Lab 02

## Root cause

HAProxy's logs show every server failing its health check at the TCP level, then the backend running out of servers:

```
[WARNING]  (8) : Server app/app1 is DOWN, reason: Layer4 connection problem, info: "Connection refused", check duration: 0ms. 2 active and 0 backup servers left. 0 sessions active, 0 requeued, 0 remaining in queue.
[WARNING]  (8) : Server app/app2 is DOWN, reason: Layer4 connection problem, info: "Connection refused", ...
[WARNING]  (8) : Server app/app3 is DOWN, reason: Layer4 connection problem, info: "Connection refused", ...
[ALERT]    (8) : backend 'app' has no server available!
```

(The process ID in parentheses and the exact durations will differ.)

The stats page shows all three servers red with **LastChk** `L4CON` (Layer 4 connection error).

`default-server check port 8081 ...` sends every health check to port **8081**. That is where production's apps expose their health endpoint, but the staging containers only listen on port **80**. Nothing listens on 8081, so every check is refused, every server goes DOWN after `fall 2` checks, and with no server left HAProxy answers `503` to every request without even trying.

The developer's test worked because they tested port 80, which is where the traffic goes. Traffic and health checks were going to different ports.

## Fix

```diff
-    default-server check port 8081 inter 2s fall 2 rise 2
+    default-server check inter 2s fall 2 rise 2
```

Without `port`, checks go to the same port as traffic (80, from each `server` line). Writing `port 80` explicitly works too.

```sh
docker compose exec haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg
docker compose restart haproxy
sleep 5
./verify.sh
```

After the restart, the logs show the servers come UP once `rise 2` checks pass, and **LastChk** becomes `L7OK` (HTTP check passed with the expected status).

## Lesson

- `503` with "No server is available" from HAProxy almost always means **every server in the backend is DOWN or in maintenance**. The logs and the stats page say why.
- The reason tells you which layer to debug: `Layer4 connection problem` / `L4CON` = nothing listening on that address and port; `Layer4 timeout` = unreachable host or firewall; `Layer7 wrong status` / `L7STS` = the app answered with an unexpected HTTP status (wrong path, missing `Host` header...).
- Test a health check by hand exactly as HAProxy sends it: same host, **same port**, same path. `port`, `addr` and `http-check send` can all make the check differ from real traffic.
- Health checks are worth it: if the apps really were broken, HAProxy would have taken them out of rotation in seconds. Do not "fix" a failing check by removing it.
