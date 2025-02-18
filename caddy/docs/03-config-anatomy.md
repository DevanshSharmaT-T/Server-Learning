# Config Anatomy

## A complete Caddyfile

```caddy
# 1. Global options: optional, must be the very first block, has no address.
{
	email admin@example.com
}

# 2. Snippet: a reusable piece of config, pulled in with `import`.
(security_headers) {
	header X-Content-Type-Options nosniff
	header Referrer-Policy strict-origin-when-cross-origin
}

# 3. Site block: everything Caddy does for one site address.
example.com {
	import security_headers
	encode gzip

	# 4. Directives with matchers.
	handle_path /api/* {
		reverse_proxy app:3000
	}

	handle {
		root * /srv/www
		file_server
	}
}

# Another site in the same file. Plain HTTP because of the http:// scheme.
http://status.example.com {
	respond "ok" 200
}
```

## Structure

```
Caddyfile
├── { global options }          ← optional, first block only
├── (snippet-name) { ... }      ← optional, reusable, used with `import`
└── site-address {              ← one or more site blocks
        directive args          ← one line = one directive
        directive args {        ← some directives take a block
            subdirective args   ← options for that directive
        }
        @name { matchers }      ← named matcher definition
    }
```

If the file has exactly one site, the braces are optional:

```caddy
localhost
reverse_proxy app:80
```

This repo always uses braces. It is clearer and you will need them as soon as you add a second site or global options.

## Syntax rules

- One directive per line. No `;` at the end.
- An opening `{` must be at the **end** of a line, after a space. A closing `}` must be on a line by itself.
- Indentation does not matter to the parser, but `caddy fmt` uses tabs. Caddy warns at startup if the file is not formatted.
- Comments start with `#` (at the start of a line, or after a space).
- Arguments with spaces need quotes: `respond "hello world"`. Backticks also work and let you use `"` inside: ``respond `{"ok":true}` ``.
- `{...}` inside an argument is a placeholder (filled per request), not a block.
- `{$NAME}` is an environment variable, substituted once when the Caddyfile is parsed. `{env.NAME}` is read at runtime instead.

## Site addresses

| Address | Listens on | Answers for | HTTPS |
| --- | --- | --- | --- |
| `:80` | port 80 | any host | No |
| `localhost` | 80 (redirect) + 443 | `localhost` | Yes, local CA |
| `example.com` | 80 (redirect) + 443 | `example.com` | Yes, ACME |
| `http://example.com` | 80 | `example.com` | No |
| `example.com:8443` | 8443 | `example.com` | Yes |
| `example.com, www.example.com` | 80 + 443 | both names | Yes |
| `*.example.com` | 80 + 443 | any subdomain | Yes (needs DNS challenge for the wildcard cert) |

When several site blocks share a port, the most specific host match wins, like Nginx's `server_name`. Two blocks with the exact same address are an error.

## Directives

A directive is a keyword followed by arguments: `reverse_proxy app:80`. Most have an optional block for extra options.

| Directive | Purpose | Example |
| --- | --- | --- |
| `root` | Folder that paths are appended to | `root * /srv` |
| `file_server` | Serve files from `root` | `file_server browse` |
| `reverse_proxy` | Forward to backends | `reverse_proxy app1:80 app2:80` |
| `respond` | Answer directly with a body and status | `respond "ok" 200` |
| `redir` | Redirect | `redir /old /new 301` |
| `rewrite` | Change the URI internally | `rewrite /app /index.html` |
| `uri` | Edit the URI: strip prefix, replace | `uri strip_prefix /api` |
| `try_files` | Rewrite to the first file that exists | `try_files {path} /index.html` |
| `header` | Set or remove response headers | `header -Server` |
| `request_header` | Set or remove request headers | `request_header X-Env prod` |
| `encode` | Compress responses | `encode zstd gzip` |
| `basic_auth` | Password protection (`basicauth` before Caddy 2.8) | see [cheatsheet](../cheatsheet.md) |
| `tls` | Certificate settings for this site | `tls internal` |
| `log` | Enable access logging | `log` |
| `handle` / `handle_path` / `route` | Group directives, control routing | see below |
| `handle_errors` | What to do when a handler returns an error | see [usecase 01](../usecases/01-static-site/) |
| `import` | Pull in a snippet or another file | `import sites/*.caddy` |

Full list: <https://caddyserver.com/docs/caddyfile/directives>.

## Matchers

A matcher token right after the directive name limits which requests the directive applies to. Without one, the directive applies to every request.

| Token | Matches | Example |
| --- | --- | --- |
| (none) | Every request | `file_server` |
| `*` | Every request (explicit) | `root * /srv` |
| `/path` | Exactly `/path`, nothing else | `respond /healthz "ok"` |
| `/path/*` | `/path/` and everything below it | `reverse_proxy /api/* app:80` |
| `@name` | A named matcher defined elsewhere in the site block | `reverse_proxy @api app:80` |

Inline path matchers must start with `/`. For anything else (file extensions, methods, headers) use a named matcher, for example `@css path *.css`.

**Path matching is exact unless you use `*`.** `/api` does not match `/api/users`. `/api/*` does not match `/api` (no trailing slash). This is the most common Caddy routing mistake. If you need both, use a named matcher: `@api path /api /api/*`.

### Named matchers

Use them when a path is not enough, or to combine conditions. All conditions inside one matcher must match (AND).

```caddy
@api_write {
	path /api/*
	method POST PUT DELETE
}
reverse_proxy @api_write app:80

# One condition: single-line form.
@internal remote_ip 10.0.0.0/8 192.168.0.0/16
respond @internal "hello, insider"

# Negation.
@not_static not path /static/*
```

Common matcher types: `path`, `path_regexp`, `host`, `method`, `header`, `query`, `remote_ip`, `client_ip`, `protocol`, `file`, `not`, `expression`. Full list: <https://caddyserver.com/docs/caddyfile/matchers>.

## Directive order: the file order does not decide

This is the part of Caddy that surprises everyone coming from Nginx.

In a site block, **Caddy does not run directives in the order you write them.** It sorts them into a fixed, built-in order first. The idea is that you can write directives in any order and get sensible behavior: `encode` always wraps `file_server`, `redir` always happens before `reverse_proxy`, and so on.

The default order (abridged; full list in the [docs](https://caddyserver.com/docs/caddyfile/directives#directive-order)):

```
root
header
redir
rewrite
uri
try_files
basic_auth
request_header
encode
templates
handle
handle_path
route
abort
error
respond
reverse_proxy
php_fastcgi
file_server
```

Example of the trap:

```caddy
:80 {
	reverse_proxy /api/* app:80
	respond "not found" 404
}
```

You might read this as "proxy `/api/*`, otherwise 404". But `respond` comes **before** `reverse_proxy` in the built-in order, and this `respond` has no matcher, so it answers **every** request, including `/api/users`, with 404. Practice: [Lab 03](../labs/03-directive-order/).

Within the same directive name, Caddy sorts by matcher: more specific paths first, no-matcher last. So `respond /healthz "ok"` runs before a bare `respond "not found" 404`.

There are three tools to take control of ordering.

### `handle`: mutually exclusive groups

```caddy
handle /api/* {
	reverse_proxy app:80
}
handle {
	respond "not found" 404
}
```

Only the **first matching** `handle` block at the same level runs. Like an `if / else if / else`. Inside each block, directives are still sorted by the built-in order. A `handle` with no matcher is the fallback and is sorted last.

This is the pattern to reach for by default when a site does more than one thing.

### `handle_path`: `handle` + strip the prefix

```caddy
handle_path /api/* {
	reverse_proxy app:80     # /api/users reaches the app as /users
}
```

Exactly the same as:

```caddy
handle /api/* {
	uri strip_prefix /api
	reverse_proxy app:80
}
```

`handle_path` accepts only a single path matcher, normally a prefix such as `/api/*`. It strips the part before the `*`. Practice: [Lab 02](../labs/02-path-not-stripped/).

| Directive | Mutually exclusive with siblings? | Strips prefix? | Inner order |
| --- | --- | --- | --- |
| `handle` | Yes | No | Built-in directive order |
| `handle_path` | Yes | Yes | Built-in directive order |
| `route` | No | No | **Exactly as written** |

### `route`: run in the order written

```caddy
route {
	header X-Step 1
	respond /maintenance "down for maintenance" 503
	reverse_proxy app:80
}
```

Inside `route`, directives run top to bottom, exactly as written. Useful when you really need a specific order, at the cost of having to think about it yourself.

### `order` global option

For plugin directives that have no built-in position, or to move a standard one:

```caddy
{
	order <directive> before <other-directive>
}
```

## Placeholders

Placeholders are filled in for each request. Most have a short form.

| Short form | Long form | Value |
| --- | --- | --- |
| `{host}` | `{http.request.host}` | Host name, no port |
| `{hostport}` | `{http.request.hostport}` | Host and port as sent |
| `{method}` | `{http.request.method}` | `GET`, `POST`, ... |
| `{path}` | `{http.request.uri.path}` | Path, no query string |
| `{query}` | `{http.request.uri.query}` | Query string, no `?` |
| `{uri}` | `{http.request.uri}` | Path and query string |
| `{scheme}` | `{http.request.scheme}` | `http` or `https` |
| `{remote_host}` | `{http.request.remote.host}` | Client IP (the direct peer) |
| `{header.X-Name}` | `{http.request.header.X-Name}` | Any request header |
| `{err.status_code}` | `{http.error.status_code}` | Inside `handle_errors` only |

Reverse proxy placeholders such as `{http.reverse_proxy.upstream.hostport}` (which backend answered) are only available inside `reverse_proxy`, for example in `header_down`.

Full list: <https://caddyserver.com/docs/caddyfile/concepts#placeholders> and <https://caddyserver.com/docs/conventions#placeholders>.

## Validate config

Always validate before reloading:

```sh
caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile           # native
docker compose exec caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile   # in this repo
```

On success it ends with `Valid configuration`. Unlike `nginx -t`, `caddy validate` goes further than syntax: it actually provisions the modules (without starting listeners), so it also catches things like an unknown load-balancing policy.

`caddy adapt --config /etc/caddy/Caddyfile --pretty` prints the JSON your Caddyfile turns into. It is the Caddy equivalent of `nginx -T`: what Caddy will really run, with the directive order resolved.
