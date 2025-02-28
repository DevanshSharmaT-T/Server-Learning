# Lab 02 — All Servers Down

**Level:** 🟡 Intermediate · **Time:** ~15 min

## Scenario

The team copied the load balancer config from production to set up a staging environment. All three app containers are running and healthy, yet every request returns:

```
503 Service Unavailable
No server is available to handle this request.
```

The developer insists: "the apps work, I can reach them from the HAProxy container."

## Start

```sh
docker compose up -d
sleep 5                          # let the health checks run
curl -i http://localhost:8080    # 503
./verify.sh                      # fails
```

Right after startup, the first few requests may succeed: HAProxy considers servers UP until enough checks have failed. Wait a few seconds.

Stats page: <http://localhost:8404/stats>

## Your task

Make `./verify.sh` pass. Change only `haproxy.cfg`.

Keep the HTTP health checks: removing `check` or `option httpchk` hides the problem instead of fixing it, and `verify.sh` checks for it.

## Useful commands

```sh
docker compose logs haproxy                                   # look for "is DOWN, reason: ..."
curl -s 'http://localhost:8404/stats;csv' | cut -d, -f1,2,18,37   # proxy, server, status, last check
docker compose exec haproxy wget -qO- http://app1:80/health   # test from inside HAProxy's container
docker compose exec haproxy haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg
docker compose restart haproxy                                # apply a fix
```

## Hints

<details><summary>Hint 1</summary>

Read the `reason:` part of the `is DOWN` log lines, or the **LastChk** column on the stats page. Did the check fail at Layer 4 (TCP connection) or Layer 7 (HTTP response)?

</details>

<details><summary>Hint 2</summary>

"Connection refused" means nothing is listening on the address and port the check connects to. Which port is that? Is it the same port the traffic goes to?

</details>

<details><summary>Hint 3</summary>

`port <n>` on a `server` or `default-server` line moves **only the health check** to another port. Try both from inside the container: `wget -qO- http://app1:8081/health` and `wget -qO- http://app1:80/health`.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
