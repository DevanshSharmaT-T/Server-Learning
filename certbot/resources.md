# Resources

## Certbot

- [Certbot user guide](https://eff-certbot.readthedocs.io/en/stable/using.html): plugins, renewal, hooks, every command-line option
- [Certbot instructions by system](https://certbot.eff.org/instructions): install for your OS and web server
- [Certbot DNS plugins](https://eff-certbot.readthedocs.io/en/stable/using.html#dns-plugins)
- Debian package: [certbot in trixie](https://packages.debian.org/trixie/certbot) (file list shows `certbot.timer` and `/etc/cron.d/certbot`)

## Let's Encrypt

- [Documentation](https://letsencrypt.org/docs/)
- [How it works](https://letsencrypt.org/how-it-works/)
- [Challenge types](https://letsencrypt.org/docs/challenge-types/)
- [Rate limits](https://letsencrypt.org/docs/rate-limits/)
- [Staging environment](https://letsencrypt.org/docs/staging-environment/)
- [Chains of trust](https://letsencrypt.org/certificates/)
- [Community forum](https://community.letsencrypt.org/): search your exact error message first

## Pebble

- [Pebble](https://github.com/letsencrypt/pebble): README with configuration, environment variables, management API
- [pebble-challtestsrv](https://github.com/letsencrypt/pebble/tree/main/cmd/pebble-challtestsrv): mock DNS and challenge server

## Standards

- [RFC 8555](https://www.rfc-editor.org/rfc/rfc8555): ACME
- [RFC 5280](https://www.rfc-editor.org/rfc/rfc5280): X.509 certificates and CRLs
- [RFC 6125](https://www.rfc-editor.org/rfc/rfc6125) and its successor [RFC 9525](https://www.rfc-editor.org/rfc/rfc9525): checking server names in certificates
- [RFC 8446](https://www.rfc-editor.org/rfc/rfc8446): TLS 1.3
- [RFC 8659](https://www.rfc-editor.org/rfc/rfc8659): CAA records
- [CA/Browser Forum Baseline Requirements](https://cabforum.org/working-groups/server/baseline-requirements/): rules public CAs follow, including maximum lifetimes

## OpenSSL

- [openssl-x509](https://docs.openssl.org/3.5/man1/openssl-x509/), [openssl-req](https://docs.openssl.org/3.5/man1/openssl-req/), [openssl-s_client](https://docs.openssl.org/3.5/man1/openssl-s_client/), [openssl-verify](https://docs.openssl.org/3.5/man1/openssl-verify/)
- [x509v3_config](https://docs.openssl.org/3.5/man5/x509v3_config/): extension syntax for `-extfile` and `-addext`

## Nginx

- [ngx_http_ssl_module](https://nginx.org/en/docs/http/ngx_http_ssl_module.html): every `ssl_*` directive, including `ssl_reject_handshake`
- [Configuring HTTPS servers](https://nginx.org/en/docs/http/configuring_https_servers.html): chains, SNI, name-based HTTPS servers
- [Mozilla SSL Configuration Generator](https://ssl-config.mozilla.org/)

## Testing tools

- [SSL Labs Server Test](https://www.ssllabs.com/ssltest/): public servers only
- [testssl.sh](https://testssl.sh/): the same checks from the command line, also for internal servers
- [crt.sh](https://crt.sh/): Certificate Transparency search; every public certificate for your domain shows up here

## Related sections

- [Nginx usecase 04 — TLS](../nginx/usecases/04-tls/), [Caddy — automatic HTTPS](../caddy/usecases/04-automatic-https/), [Traefik](../traefik/)
- [systemd usecase 04 — Timers](../systemd/usecases/04-timers/): how `certbot.timer` works
