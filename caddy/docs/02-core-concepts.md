# Core Concepts

## The big picture

```
                         ┌──────────────── Caddy ─────────────────┐
 Caddyfile ──adapter──>  │  JSON config (the real config)         │
                         │                                        │
 admin API :2019 ──────> │  apps:                                 │
 (localhost only)        │    http ── servers ── routes ──┬─ file_server ──> /srv
                         │    tls  ── certificates        └─ reverse_proxy ─> app:80
                         │    pki  ── local CA                    │
                         └────────────────────────────────────────┘
                                         │
                              /data: certs, keys, CA
```

Read it as: you write a Caddyfile, Caddy converts it to JSON, and the JSON is loaded into the running process through the admin API. Everything else in this doc expands one part of that picture.

## One process, Go concurrency

Caddy is a single Go process. There is no master/worker split like Nginx. Go schedules many lightweight goroutines (roughly, one per connection) over a few OS threads, so thousands of idle connections are cheap.

Consequences you will notice:

- `ps` inside the container shows just one `caddy` process.
- Memory use is somewhat higher than Nginx for the same traffic, but rarely a problem.
- A reload swaps the config inside the same process. In-flight requests finish on the old config; no connections are dropped.

## The config is JSON. The Caddyfile is a convenience.

Caddy's native configuration is a JSON document. It is complete and precise, but long. The **Caddyfile** is a shorter, human-friendly format. A component called an **adapter** converts it to JSON before loading.

This Caddyfile:

```caddy
:80 {
	reverse_proxy app:80
}
```

becomes roughly this JSON (see it yourself with `caddy adapt --pretty`):

```json
{
  "apps": {
    "http": {
      "servers": {
        "srv0": {
          "listen": [":80"],
          "routes": [
            { "handle": [ { "handler": "reverse_proxy", "upstreams": [ { "dial": "app:80" } ] } ] }
          ]
        }
      }
    }
  }
}
```

| | Caddyfile | JSON |
| --- | --- | --- |
| Who writes it | Humans | Programs, or humans who need a feature the Caddyfile lacks |
| Length | Short | Long |
| Features | Almost everything | Everything |
| How it is loaded | Adapted to JSON first | Loaded directly |
| Used in this repo | Yes | Only to look at (`caddy adapt`) |

Rule of thumb: use the Caddyfile. Look at the adapted JSON when you need to understand exactly what Caddy will do, for example the final order of handlers.

## The admin API (`localhost:2019`)

A running Caddy listens on `localhost:2019` for its admin API. It is how config gets into Caddy, even when you use the command line:

| You run | What actually happens |
| --- | --- |
| `caddy run --config Caddyfile` | Start, adapt the file, load the JSON |
| `caddy reload --config Caddyfile` | Adapt the file, `POST` the JSON to `localhost:2019/load` of the running instance |
| `caddy stop` | `POST localhost:2019/stop` |

You can also talk to it directly:

```sh
curl localhost:2019/config/                     # current config as JSON
curl localhost:2019/reverse_proxy/upstreams     # backends, request counts, failures
```

It binds to `localhost` only, on purpose: anyone who can reach it can change your server. Never publish port `2019`. Disable it entirely with the global option `admin off` (then `caddy reload` stops working too).

## Automatic HTTPS

When a site address contains a host name, Caddy enables HTTPS for it automatically:

1. **Gets a certificate.** For a public domain (`example.com`): from Let's Encrypt or ZeroSSL using the ACME protocol. For `localhost`, IP addresses, and internal names: from Caddy's own local certificate authority.
2. **Renews it** well before it expires, in the background.
3. **Redirects HTTP to HTTPS** by adding a listener on port 80 that answers with redirects.
4. **Stores** certificates and keys in the data directory (`/data` in Docker), so restarts reuse them.

What decides whether automatic HTTPS kicks in is the **site address**:

| Address | HTTPS? |
| --- | --- |
| `example.com` | Yes, public certificate (ACME) |
| `localhost`, `127.0.0.1`, `app.internal` | Yes, local CA certificate |
| `:80`, `http://example.com`, `http://localhost` | No, plain HTTP only |
| `:443` | HTTPS only for names configured elsewhere, or on-demand TLS; avoid as a beginner |

This repo's usecases 01–03 use `:80` so they stay plain HTTP. [Usecase 04](../usecases/04-automatic-https/) turns HTTPS on.

ACME needs the outside world to reach you: for the default HTTP challenge, Let's Encrypt connects to your domain on port 80 (or 443 for the TLS-ALPN challenge). That is why a public certificate cannot be obtained for a laptop behind a home router without a DNS challenge.

## Modules

Everything in Caddy is a **module**: the HTTP server, each handler (`reverse_proxy`, `file_server`, `encode`), each matcher (`path`, `host`), each certificate issuer (`acme`, `internal`), each load-balancing policy. Modules have namespaced IDs:

```
http.handlers.reverse_proxy
http.handlers.file_server
http.matchers.path
tls.issuance.acme
http.reverse_proxy.selection_policies.round_robin
```

`caddy list-modules` prints every module in your binary. Third-party plugins are just more modules, compiled in with `xcaddy`. In the Caddyfile you rarely see module IDs; each **directive** maps to one or more modules for you.

## Key terms

| Term | Meaning |
| --- | --- |
| **Caddyfile** | Human-friendly config format, converted to JSON by the `caddyfile` adapter |
| **adapter** | Converts another format (Caddyfile) to Caddy's JSON |
| **site block** | `address { ... }`: everything Caddy does for one site |
| **site address** | `example.com`, `:80`, `localhost`: decides listen port, host matching, and HTTPS |
| **directive** | One instruction in a site block: `reverse_proxy app:80` |
| **subdirective** | Option inside a directive's block: `lb_policy round_robin` |
| **matcher** | Decides which requests a directive applies to: `/api/*`, `@post` |
| **placeholder** | Value filled in per request: `{host}`, `{uri}`, `{remote_host}` |
| **global options** | First block with no address: settings for the whole server |
| **admin API** | HTTP endpoint on `localhost:2019` that loads and inspects config |
| **ACME** | Protocol used to get certificates automatically from Let's Encrypt and others |
| **local CA** | Caddy's own certificate authority for `localhost` and internal names |
| **upstream** | A backend that `reverse_proxy` forwards to |
| **module** | A compiled-in component; everything in Caddy is one |
