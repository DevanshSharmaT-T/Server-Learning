# Solution — Lab 01

## Root cause

Two mistakes. Caddy reports them one at a time, in this order, because it first parses the file into blocks and only then interprets the directives.

1. **Missing `}`.** The `handle_errors {` block is never closed. The `}` on the last line closes `handle_errors`, so the `:80 {` site block is still open when the file ends. Caddy fails to adapt the Caddyfile with an error about reaching the end of the file (EOF) inside an unclosed block. The line number it gives is the end of the file, not the place where the brace is missing.

2. **Typo in a directive.** After the brace is fixed, the error becomes:

   ```
   unrecognized directive: file_sever
   ```

   preceded by the file and line (`/etc/caddy/Caddyfile:6`) and, in newer versions, followed by a hint to check the Caddyfile's structure. `file_sever` should be `file_server`.

## Fix

```diff
 :80 {
 	root * /srv
 	encode gzip

-	file_sever
+	file_server

 	# Short plain-text error responses instead of an empty body.
 	handle_errors {
 		respond "{err.status_code} {err.status_text}"
-
+	}
 }
```

```sh
docker compose run --rm caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
docker compose up -d
./verify.sh
```

`caddy validate` ends with `Valid configuration` when the file is good.

## Lesson

- Run `caddy validate` before every reload or deploy. In CI, run it against every Caddyfile change, with the same image version you deploy.
- Caddy reports one error at a time, and structure errors (braces) come before directive errors. Fix, validate, repeat.
- For brace problems, the reported line is where Caddy *noticed* something was wrong, often the end of the file. `caddy fmt` re-indents the file and makes it obvious where each block really ends.
- A failed config at startup stops the container. A failed `caddy reload` on a running server is harmless: Caddy keeps the old config.
