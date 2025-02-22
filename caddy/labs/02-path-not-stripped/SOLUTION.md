# Solution — Lab 02

## Root cause

Two separate mistakes stacked on each other.

1. **The matcher only matches one exact path.** `handle /api` matches a request for exactly `/api`. `/api/users/42` does not match it, so the request falls through to the fallback `handle` and gets `frontend`. Caddy path matchers are exact unless they contain `*`.

2. **The prefix is not removed.** After changing the matcher to `/api/*`, requests reach the API, but whoami shows:

   ```
   GET /api/users/42 HTTP/1.1
   ```

   `handle` only decides *whether* the block runs. It does not touch the path, so the API receives `/api/users/42` and, being a real API, would answer 404 because it only knows `/users/42`.

`handle_path` fixes both at once: it takes a prefix matcher and strips that prefix before running its block.

## Fix

```diff
 :80 {
 	# The users API now lives behind the main site under /api.
-	handle /api {
+	handle_path /api/* {
 		reverse_proxy users-api:80
 	}
```

```sh
docker compose exec -w /etc/caddy caddy caddy reload
./verify.sh
```

An equivalent, more explicit fix keeps `handle` and strips the prefix yourself:

```caddy
handle /api/* {
	uri strip_prefix /api
	reverse_proxy users-api:80
}
```

Use that form when you need a matcher `handle_path` cannot take, for example a named matcher that also matches `/api` without a trailing slash.

## Lesson

- Caddy path matchers are exact: `/api` is one path, `/api/*` is a prefix. Almost every proxy route wants the `*`.
- `handle` routes; `handle_path` routes and strips the prefix. In Nginx terms: `handle_path /api/*` is `location /api/ { proxy_pass http://app/; }`.
- Caddy never changes the query string when stripping a prefix.
- When a proxy "does nothing", check which block actually handled the request. A fallback `handle` hides routing mistakes by always answering something.
