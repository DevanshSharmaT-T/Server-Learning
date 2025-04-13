# 02 — A Local CA

**Level:** 🟡 Intermediate · **Time:** ~30 min

## Goal

Build the same chain public CAs use: a root CA, an intermediate CA, and a server certificate signed by the intermediate. Serve it with Nginx, verify the chain, and make the system trust your root.

## Diagram

```
 Learn Root CA            self-signed, 10 years      root.crt  (clients keep this)
   └─ signs
      Learn Intermediate CA  CA:TRUE, pathlen:0     intermediate.crt ┐ www.fullchain.pem
         └─ signs                                                    │ (Nginx sends both)
            www.example.test  CA:FALSE, 90 days     www.crt ─────────┘

 curl --cacert root.crt ──TLS──> Nginx :443 ── sends www.crt + intermediate.crt
```

## Files

| File | Purpose |
| --- | --- |
| `Dockerfile` | Same base as every setup here, plus the files below |
| `docker-compose.yml` | One service, `box`. No ports published. |
| `bin/make-certs.sh` | Creates the CA and the server certificate in `/root/ca` on first start |
| `bin/start.sh` | Runs `make-certs.sh` once, then Nginx in the foreground |
| `ext/intermediate.ext` | X.509 extensions for the intermediate |
| `ext/server.ext` | X.509 extensions for the server certificate |
| `nginx/site.conf` | HTTPS server for `www.example.test` |
| `verify.sh` | Checks extensions, the chain, and what Nginx sends |

## Run

```sh
docker compose up -d --build
docker compose exec box bash
cd /root/ca && ls
```

## Walkthrough

### Why an intermediate?

The root key signs very rarely, so it can be kept offline. The intermediate does the daily signing. If the intermediate key leaks, the root revokes it and signs a new one; every client keeps trusting the same root. Let's Encrypt works this way too.

### The three steps

Read `bin/make-certs.sh` next to this. Each certificate follows the same pattern:

```sh
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out www.key    # 1. key
openssl req -new -key www.key -subj "/CN=www.example.test" -out www.csr       # 2. request
openssl x509 -req -in www.csr -CA intermediate.crt -CAkey intermediate.key \
  -CAcreateserial -days 90 -extfile /etc/learn/server.ext -out www.crt        # 3. sign
```

The **CSR** (certificate signing request) contains the public key and the requested name, signed with the private key to prove possession. The CA never sees the private key. This is exactly what Certbot sends to Let's Encrypt.

```sh
openssl req -in www.csr -noout -subject -verify      # Certificate request self-signature verify OK
```

### Extensions decide what a certificate may do

```sh
openssl x509 -in intermediate.crt -noout -ext basicConstraints,keyUsage
openssl x509 -in www.crt -noout -ext basicConstraints,keyUsage,extendedKeyUsage,subjectAltName
```

| Extension | Intermediate | Server |
| --- | --- | --- |
| `basicConstraints` | `CA:TRUE, pathlen:0`: may sign, but only leaf certificates | `CA:FALSE`: may not sign anything |
| `keyUsage` | `keyCertSign, cRLSign` | `digitalSignature` |
| `extendedKeyUsage` | (none) | `serverAuth`: TLS server only |
| `subjectAltName` | (none) | `www.example.test`, `example.test` |
| `authorityKeyIdentifier` | Points at the root's key | Points at the intermediate's key |

The root uses the defaults of `req -x509` in Debian's `openssl.cnf`: `CA:TRUE` plus key identifiers.

### Verify the chain

```sh
openssl verify -CAfile root.crt intermediate.crt
# intermediate.crt: OK
openssl verify -CAfile root.crt -untrusted intermediate.crt www.crt
# www.crt: OK
openssl verify -CAfile root.crt www.crt
# error 20 at 0 depth lookup: unable to get local issuer certificate
```

`-CAfile` is what you trust. `-untrusted` is extra certificates the verifier may use to build a path, but not trust by themselves. A TLS server's chain plays the `-untrusted` role.

### What Nginx sends

```sh
openssl s_client -connect 127.0.0.1:443 -servername www.example.test -showcerts </dev/null 2>/dev/null \
  | grep -E '^ *[0-9] s:|i:'
```

```
 0 s:CN = www.example.test
   i:CN = Learn Intermediate CA
 1 s:CN = Learn Intermediate CA
   i:CN = Learn Root CA
```

(Spacing and extra lines differ between OpenSSL versions.)

`s:` subject, `i:` issuer. Each certificate's issuer is the next one's subject. The root is not sent: a root the client does not already have is useless.

### Trust the root, system-wide

`curl --resolve` sends the request to 127.0.0.1 while keeping the host name for SNI and certificate checks, like a DNS entry for one command:

```sh
curl --resolve www.example.test:443:127.0.0.1 https://www.example.test/
# curl: (60) SSL certificate problem: unable to get local issuer certificate

cp /root/ca/root.crt /usr/local/share/ca-certificates/learn-root.crt
update-ca-certificates                       # 1 added, 0 removed; done.
curl --resolve www.example.test:443:127.0.0.1 https://www.example.test/
# hello from www.example.test over TLSv1.3
```

`update-ca-certificates` adds every `*.crt` in `/usr/local/share/ca-certificates/` to `/etc/ssl/certs/ca-certificates.crt`. The `.crt` extension is required there. Browsers on desktops may keep their own store (Firefox does).

Undo: `rm /usr/local/share/ca-certificates/learn-root.crt && update-ca-certificates --fresh`.

## Verify

```sh
./verify.sh
```

## Gotchas

- **The root key is the whole CA.** Anyone with `root.key` can issue a certificate for any name your machines will trust. Here it is a lab; in real life use an offline machine or a tool such as step-ca, and consider `nameConstraints` to limit the names it may sign.
- **`-days` on the root** decides when everything breaks at once. Write the date down.
- **`.crt` only**: `update-ca-certificates` ignores `learn-root.pem`.
- **Order in the full chain**: server certificate first. With the intermediate first, Nginx refuses to start, because the key matches the first certificate in the file ([Lab 04](../../labs/04-key-mismatch/) shows that error).
- Each `x509 -req -CAcreateserial` writes `<CA>.srl` with the next serial. Serials must be unique per CA.

## Try next

- Add `DNS:api.example.test` to `ext/server.ext`, rebuild with `docker compose up -d --build`, and check with `curl --resolve api.example.test:443:127.0.0.1`.
- Sign a second intermediate with the first one, then a server certificate with the second. Why does `openssl verify` refuse the server certificate? (`pathlen:0`)
- `openssl x509 -in www.crt -noout -text | grep -A1 'Key Identifier'` and compare with `intermediate.crt`.

## Clean up

```sh
docker compose down
```
