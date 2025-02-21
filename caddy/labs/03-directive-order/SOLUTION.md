# Solution — Lab 03

## Root cause

Caddy does not run directives in file order. Inside a site block it sorts them into its built-in [directive order](https://caddyserver.com/docs/caddyfile/directives#directive-order), and in that order `respond` comes **before** `reverse_proxy`:

```
...
handle
handle_path
route
abort
error
respond          <- both respond lines run here
reverse_proxy    <- only reached if no respond answered
...
```

Same-named directives are then sorted by their matchers: the more specific path first, no matcher last. So the effective order is:

1. `respond /healthz "ok" 200`: only for `/healthz`.
2. `respond "not found" 404`: **no matcher, so every request**. It answers `/api/users` and everything else.
3. `reverse_proxy /api/* app:80`: never reached.

Before the deploy there was no matcher-less `respond`, so `/api/*` fell through to `reverse_proxy` and the bug was invisible.

`caddy adapt --pretty` shows this directly: in the JSON, the route with `"handler": "reverse_proxy"` comes after both `respond` routes.

## Fix

Make the three cases mutually exclusive with `handle`:

```diff
 :80 {
 	# Health check for the load balancer in front of us.
-	respond /healthz "ok" 200
+	handle /healthz {
+		respond "ok" 200
+	}

 	# The application.
-	reverse_proxy /api/* app:80
+	handle /api/* {
+		reverse_proxy app:80
+	}

 	# Added in the last deploy: scanners hitting random URLs should get a
 	# clean 404 instead of anything else.
-	respond "not found" 404
+	handle {
+		respond "not found" 404
+	}
 }
```

```sh
docker compose exec -w /etc/caddy caddy caddy reload
./verify.sh
```

Only the first matching `handle` runs. The one without a matcher is always sorted last, so it is a true fallback.

Another valid fix is `route`, which runs directives in exactly the order written:

```caddy
route {
	respond /healthz "ok" 200
	reverse_proxy /api/* app:80
	respond "not found" 404
}
```

This works because `reverse_proxy` answers `/api/*` and stops the chain before the last line. `handle` is usually preferred: it keeps Caddy's sensible ordering inside each block and states the intent ("one of these") explicitly.

## Lesson

- In a Caddyfile, the position of a directive in the file does not decide when it runs. The built-in directive order does.
- A directive with no matcher applies to every request. A matcher-less `respond`, `redir`, or `error` will shadow everything that sorts after it.
- When a site does more than one thing, wrap each case in `handle` (or `handle_path`). Treat bare directives at the top level as "applies to the whole site".
- `caddy adapt --pretty` shows the real execution order. Use it whenever routing surprises you.
