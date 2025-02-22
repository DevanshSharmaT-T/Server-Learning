# Troubleshooting

First steps, always:

```sh
docker compose run --rm caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile   # is the config valid?
docker compose logs caddy        # or: journalctl -u caddy
curl -v http://localhost:8080    # what exactly comes back?
```

`docker compose run --rm` works even when the `caddy` container keeps crashing, because it starts a fresh throwaway container. `exec` needs a running one.

Caddy's errors are long because they wrap each other: `adapting config using caddyfile: ... : <the real problem>`. **Read the end of the message first.** Messages from the Caddyfile adapter also include `file:line`.

Wording below is quoted where it is stable. Exact text can differ slightly between Caddy versions; search for the distinctive part.

---

## `unrecognized directive: <name>`

**Cause:** A word at the start of a line in a site block is not a known directive. Usually a typo (`reverse_prxy`, `file_sever`), a directive from a plugin your binary does not include, or a directive written at the wrong nesting level (for example a subdirective like `lb_policy` outside its `reverse_proxy { }` block).

Newer versions add a hint about checking the Caddyfile structure (nesting and braces) after the name. That hint matters: a missing `{` or `}` somewhere above can make a perfectly valid directive appear in the wrong place.

**Fix:** Check the spelling against the [directive list](https://caddyserver.com/docs/caddyfile/directives). If it is a plugin directive, check `caddy list-modules`. Practice: [Lab 01](../labs/01-config-wont-load/).

---

## Unbalanced braces

**Symptom:** Caddy refuses to adapt the Caddyfile and the error points somewhere that looks fine, often the last line of the file, or mentions an unexpected end of file (EOF) or an unexpected `}`.

**Cause:** A block was opened and never closed (the parser keeps reading until the file ends), or there is a `}` with no matching `{`. Also common: putting the `{` on its own line instead of at the end of the line with the address or directive.

**Fix:** Count braces from the top. Run `caddy fmt` on the file: the indentation it produces shows exactly where Caddy thinks each block ends.

---

## `ambiguous site definition: <address>`

**Cause:** Two site blocks have the same address, for example two `:80 { }` blocks, or two `localhost { }` blocks. Common after copy-pasting a block or `import`ing a file that defines a site you already have.

**Fix:** Merge them into one block, or give them different addresses.

---

## `listen tcp :80: bind: address already in use`

This appears at the end of a longer "loading config" error.

**Cause:** Another process holds the port: another Caddy, Nginx, Apache, or a container. With automatic HTTPS, Caddy needs **both** 80 and 443 (or your `http_port`/`https_port`) even if you only think about one.

**Fix:**

```sh
sudo ss -ltnp | grep -E ':(80|443) '
```

Stop that process, or map different host ports in compose.

---

## `listen tcp :80: bind: permission denied`

**Cause:** Native install, running Caddy as a normal user. Ports below 1024 need root or the `CAP_NET_BIND_SERVICE` capability. The official packages' systemd unit grants this capability; running the binary by hand does not.

**Fix:** Use the systemd service, or `sudo setcap cap_net_bind_service=+ep $(which caddy)`, or use high ports while developing.

---

## `caddy reload` fails with `connection refused` to `localhost:2019`

**Cause:** `caddy reload` talks to the admin API of the **running** instance. It got no answer because:

1. Caddy is not running (crashed, or you are in the wrong container), or
2. the admin API is disabled (`admin off`) or moved (`admin <address>`) in the global options.

**Fix:** Check `docker compose ps`. If admin is moved, pass `--address` to `caddy reload`. If it is off, restart the container instead of reloading.

---

## `502 Bad Gateway`

The `http.log.error` entry in `docker compose logs caddy` contains the real reason. Common ones (these are Go's own network errors, quoted inside Caddy's log entry):

```
dial tcp 172.18.0.3:80: connect: connection refused
dial tcp: lookup app on 127.0.0.11:53: no such host
```

| Error text | Means |
| --- | --- |
| `connect: connection refused` | The host exists but nothing listens on that port: wrong port, or the app listens on `127.0.0.1` inside its container |
| `no such host` | The name does not resolve: typo, container stopped or removed, not on the same Docker network |
| `i/o timeout` | Packets go nowhere: firewall, wrong IP |

**Fix:**

1. Is the backend running? `docker compose ps`
2. Is the port in `reverse_proxy` the port the app listens on **inside** its container (not the host-mapped port)?
3. Does the app listen on `0.0.0.0`, not `127.0.0.1`?
4. Test from inside the Caddy container: `docker compose exec caddy wget -qO- http://app:80/`

Unlike Nginx, Caddy does **not** resolve upstream names at startup. A missing backend never stops Caddy from starting; it shows up as 502 on the first request.

---

## `503 Service Unavailable` with `no upstreams available`

**Cause:** Every upstream in the `reverse_proxy` is currently marked unhealthy, by active health checks (`health_uri`) or passive ones (`max_fails`), so Caddy did not even try.

**Fix:**

1. `docker compose exec caddy wget -qO- http://localhost:2019/reverse_proxy/upstreams` shows each upstream and its failure count.
2. Check the health endpoint yourself: is `health_uri` a path the app really answers with 2xx? A typo there marks every backend down even though the app is fine.
3. Passive checks keep a backend down for `fail_duration` after a failure. Wait, or lower it.

---

## `Client sent an HTTP request to an HTTPS server.`

**Cause:** You sent plain `http://` to a port where Caddy speaks TLS, for example `curl http://localhost:8443`. This is Go's standard response to that mistake.

**Fix:** Use `https://` for that port. Use the HTTP port for `http://` (Caddy redirects it to HTTPS).

---

## Browser or curl says the certificate is not trusted (local HTTPS)

**Symptom:** For `localhost` or `tls internal` sites, curl fails with a certificate verification error, browsers show a warning.

**Cause:** The certificate is signed by Caddy's local CA, which your machine does not trust. On a native install Caddy tries to add its root to the system trust store (and may ask for a password). In Docker it cannot reach your host's trust store.

**Fix:** Copy the root certificate out and trust it explicitly (see [usecase 04](../usecases/04-automatic-https/)):

```sh
docker compose exec -T caddy cat /data/caddy/pki/authorities/local/root.crt > root.crt
curl --cacert root.crt https://localhost:8443
```

If clients that used to trust it suddenly stop: the `/data` volume was lost and Caddy generated a new CA. See [operations](04-operations.md#data-and-config-directories).

---

## Public certificate is never obtained

**Symptom:** Site works on HTTP but HTTPS fails; logs show repeated certificate attempts with errors from the ACME server, then retries with growing delays.

**Causes, in order of likelihood:**

1. DNS for the domain does not point to this server yet (`dig +short example.com`).
2. Port 80 and/or 443 is not reachable from the internet: firewall, cloud security group, home router without port forwarding.
3. Another proxy or CDN in front answers the challenge instead of Caddy.
4. Rate limits after many attempts, often caused by a missing `/data` volume.

**Fix:** Fix DNS and ports first. While testing, use Let's Encrypt's staging environment so failures do not count against production limits:

```caddy
{
	acme_ca https://acme-staging-v02.api.letsencrypt.org/directory
}
```

Remove it once it works (staging certificates are not trusted by browsers).

---

## Request matches the wrong thing, or is ignored

**Symptom:** `/api/users` gets the fallback response, or a 404 appears where the proxy should answer.

**Causes:**

1. **Path matchers are exact.** `/api` matches only `/api`. You almost always want `/api/*`.
2. **Directive order.** Directives are sorted by the built-in order, not file order. A `respond` with no matcher runs before `reverse_proxy` and answers everything. Wrap alternatives in `handle` blocks. See [config anatomy](03-config-anatomy.md#directive-order-the-file-order-does-not-decide). Practice: [Lab 03](../labs/03-directive-order/).
3. A different site block is matching. Check the `Host` header you send against the site addresses.

To see the final order Caddy uses, read the adapted JSON: `caddy adapt --config Caddyfile --pretty`. Routes run top to bottom there.

---

## Backend sees the wrong path

**Cause:** `handle` does not change the path. `handle_path` strips the matched prefix.

```caddy
handle /api/* {
	reverse_proxy app:80      # /api/users -> app receives /api/users
}
handle_path /api/* {
	reverse_proxy app:80      # /api/users -> app receives /users
}
```

Practice: [Lab 02](../labs/02-path-not-stripped/).

---

## Config change has no effect

**Causes, in order of likelihood:**

1. You did not reload. `docker compose exec -w /etc/caddy caddy caddy reload`
2. The container still sees the old file (single-file bind mount + editor that replaces the file). Check with `docker compose exec caddy cat /etc/caddy/Caddyfile`, then `docker compose up -d --force-recreate caddy`. See [operations](04-operations.md#edited-the-caddyfile-but-nothing-changed).
3. The reload failed and Caddy kept the old config. Read what `caddy reload` printed.
4. Directive order or a different `handle` block is matching (see above).
5. Browser cache, especially for redirects (Caddy's HTTPS redirect is a permanent `308`). Test with `curl`, not the browser.

---

## Redirect loop behind another proxy or CDN

**Symptom:** Browser reports too many redirects.

**Cause:** Something in front of Caddy (a CDN, a cloud load balancer) terminates HTTPS and talks plain HTTP to Caddy. Caddy sees HTTP, redirects to HTTPS, the front proxy turns that into HTTP again, and so on.

**Fix:** Either make the front proxy connect to Caddy over HTTPS, or give Caddy an `http://` site address so it does not redirect, and set `trusted_proxies` (in the `servers` global option) so Caddy believes the front proxy's `X-Forwarded-*` headers.
