# Troubleshooting

## First questions

1. **What does the client see?** `curl -v https://name/` and `openssl s_client -connect host:443 -servername name </dev/null`. The `Verify return code:` line names the problem.
2. **What does the server send?** `-showcerts`: how many certificates, which names, which dates.
3. **What does Certbot say?** `/var/log/letsencrypt/letsencrypt.log` has every request and answer.

Error messages below are typical for current curl and OpenSSL 3. Wording differs between versions; match on the key words.

## Client errors

| Message | Cause | Fix | Lab / usecase |
| --- | --- | --- | --- |
| `certificate has expired` (`Verify return code: 10`) | Past `notAfter`, on the served certificate or an intermediate | Renew; check that the server reloaded | [Lab 01](../labs/01-expired-certificate/) |
| `certificate is not yet valid` (`9`) | Client clock behind, or certificate issued with a future `notBefore` | Fix NTP on the client | |
| `unable to get local issuer certificate` (`20`) | Server sends no intermediate, or the client lacks the root | Serve `fullchain.pem`; install the root for private CAs | [Lab 02](../labs/02-incomplete-chain/) |
| `self-signed certificate` (`18`) | Self-signed and not trusted | `--cacert`, or a real certificate | [Usecase 01](../usecases/01-openssl-basics/) |
| `self-signed certificate in certificate chain` (`19`) | Chain ends at a root the client does not trust; often a corporate TLS-inspecting proxy | Trust that root, or bypass the proxy | |
| `no alternative certificate subject name matches target host name` / `hostname mismatch` (`62`) | Name missing from SAN | Add the name (`-d`, `--expand`) | [Lab 03](../labs/03-hostname-mismatch/) |
| `unrecognized name` / handshake failure | Server has no certificate for that SNI name (`ssl_reject_handshake`), or the client sent no SNI | Add a `server_name`; pass `-servername` | [Usecase 03](../usecases/03-nginx-https/) |
| `wrong version number` | Speaking TLS to a plain HTTP port (`https://host:80`) | Right port or scheme | |
| `unsupported protocol` / `no protocols available` | Client and server share no TLS version | Allow TLS 1.2 and 1.3 | |

## Server errors (Nginx)

| Message | Cause | Fix |
| --- | --- | --- |
| `SSL_CTX_use_PrivateKey(...) failed (... key values mismatch)` | Key does not belong to the first certificate in `ssl_certificate` | Matching pair; server certificate first in the chain file ([Lab 04](../labs/04-key-mismatch/)) |
| `cannot load certificate "...": ... No such file` | Wrong path, or Certbot has not issued yet | `certbot certificates`; point at `live/` |
| `no "ssl_certificate" is defined for the "listen ... ssl" directive` | `listen 443 ssl` without a certificate | Add one, or `ssl_reject_handshake on` for a default server |
| Old certificate still served after renewal | No reload since renewal | Deploy hook with `nginx -s reload` / `systemctl reload nginx` ([usecase 06](../usecases/06-renewal/)) |

## Certbot errors

| Message (part) | Cause | Fix |
| --- | --- | --- |
| `Certbot failed to authenticate some domains` + `unauthorized` + `404` | Challenge file not reachable at `/.well-known/acme-challenge/` | Test with a file of your own; check `root` vs `alias` ([Lab 05](../labs/05-http01-challenge-fails/)) |
| `... Timeout during connect (likely firewall problem)` | Port 80 closed, or DNS points elsewhere | Open port 80; check A **and** AAAA records |
| `DNS problem: NXDOMAIN looking up A for ...` | The name does not exist in public DNS | Create the record, wait for propagation |
| `Incorrect TXT record ... found at _acme-challenge...` / `No TXT record found` | DNS-01 record missing or not propagated yet | Longer wait in the hook; check every authoritative server |
| `CAA record for ... prevents issuance` | Domain allows other CAs only | Add `CAA 0 issue "letsencrypt.org"` |
| `too many certificates ... already issued` / `too many failed authorizations` | Let's Encrypt rate limits | Wait; test with `--dry-run` / `--test-cert` first |
| `Another instance of Certbot is already running.` | Two runs at once (timer plus cron, two containers) | One scheduler only |
| `certificate verify failed` talking to the ACME server | Client does not trust the ACME API (Pebble, private CA, TLS-inspecting proxy) | `REQUESTS_CA_BUNDLE`, or install that root |
| `Certificate not yet due for renewal` | Not an error | `--force-renewal` only if you must |

## Useful one-liners

```sh
# Everything about the served certificate
openssl s_client -connect host:443 -servername host -showcerts </dev/null 2>/dev/null \
  | grep -E '^ *[0-9] s:|i:|Verify return'

# Does Nginx's key match its certificate?
[ "$(openssl x509 -in fullchain.pem -noout -pubkey)" = "$(openssl pkey -in privkey.pem -pubout)" ] && echo ok

# Is the challenge path served? (run where the CA would connect from: outside)
echo ok | sudo tee /var/www/acme/.well-known/acme-challenge/test
curl -i http://example.com/.well-known/acme-challenge/test

# What would renewal do?
certbot renew --dry-run
```
