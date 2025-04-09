# 01 — OpenSSL Basics

**Level:** 🟢 Beginner · **Time:** ~25 min

## Goal

Make a private key and a self-signed certificate, read every important field, and connect to a TLS server with `openssl s_client` and `curl`. Learn what "trusting a certificate" means in practice.

## Diagram

```
 ┌─ container box (debian:13) ───────────────────────────────────────────┐
 │                                                                       │
 │  /root/tls/self.key ── private key (secret)                           │
 │  /root/tls/self.crt ── public key + name + dates, signed by self.key  │
 │                                                                       │
 │  openssl s_server :4433  <──TLS──  openssl s_client / curl            │
 └───────────────────────────────────────────────────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `Dockerfile` | Debian with OpenSSL, Nginx and Certbot (same base in every setup here) |
| `docker-compose.yml` | One service, `box`. No ports published. |
| `bin/start.sh` | Creates key and certificate on first start, runs `openssl s_server` |
| `verify.sh` | Checks the files, the key pair, and both clients |

## Run

```sh
docker compose up -d --build
docker compose exec box bash
```

Every command below runs **inside** the container, in `/root/tls`:

```sh
cd /root/tls
```

## Walkthrough

### How the certificate was made

```sh
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -noenc \
  -keyout self.key -out self.crt -days 30 \
  -subj "/CN=localhost" \
  -addext "subjectAltName=DNS:localhost,IP:127.0.0.1"
```

| Option | Meaning |
| --- | --- |
| `req -x509` | Make a certificate directly, not a signing request |
| `-newkey ec -pkeyopt ec_paramgen_curve:P-256` | New ECDSA key on curve P-256. `-newkey rsa:2048` makes RSA. |
| `-noenc` | Do not encrypt the key with a passphrase (servers must read it unattended). Older OpenSSL called this `-nodes`. |
| `-days 30` | Valid from now for 30 days |
| `-subj "/CN=localhost"` | The subject name. Browsers and curl **ignore** CN for host names. |
| `-addext "subjectAltName=..."` | The names the certificate is valid for. This is what clients check. |

### Keys

```sh
openssl pkey -in self.key -noout -text | head -3     # Private-Key: (256 bit field size)
openssl pkey -in self.key -pubout                    # the public half
ls -l self.key                                       # -rw------- root root
```

The public key goes into the certificate. The private key never leaves the server. Anyone with `self.key` can pretend to be this server.

Try making both key types and compare sizes:

```sh
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out /tmp/ec.key
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out /tmp/rsa.key
wc -c /tmp/ec.key /tmp/rsa.key
```

ECDSA P-256 is the default key type of current Certbot. RSA 2048 is still the most compatible.

### Read the certificate

```sh
openssl x509 -in self.crt -noout -subject -issuer -dates -serial
openssl x509 -in self.crt -noout -ext subjectAltName
openssl x509 -in self.crt -noout -fingerprint -sha256
openssl x509 -in self.crt -noout -text                # everything
```

| Field | Here |
| --- | --- |
| `subject` | `CN=localhost` |
| `issuer` | `CN=localhost`, the same: **self-signed** |
| `notBefore` / `notAfter` | Now and in 30 days (UTC) |
| `X509v3 Subject Alternative Name` | `DNS:localhost, IP Address:127.0.0.1` |
| `X509v3 Basic Constraints` | `CA:TRUE`, a default for `req -x509` in Debian's `openssl.cnf` |

Does the key match the certificate? Compare the public keys:

```sh
openssl x509 -in self.crt -noout -pubkey | sha256sum
openssl pkey -in self.key -pubout | sha256sum          # same hash
```

Expires soon?

```sh
openssl x509 -in self.crt -noout -checkend 86400 && echo "valid for 1 more day"
```

### PEM and DER

```sh
head -1 self.crt                                      # -----BEGIN CERTIFICATE-----
openssl x509 -in self.crt -outform DER -out /tmp/self.der
wc -c self.crt /tmp/self.der                          # DER is smaller: binary, no Base64
```

PEM is Base64 of DER between `BEGIN` / `END` lines. Linux servers use PEM; `.crt`, `.pem` and `.cer` are only naming habits. A PEM file can hold several certificates one after another (a chain).

### Connect with s_client

```sh
openssl s_client -connect localhost:4433 -servername localhost </dev/null
```

Near the end:

```
Verify return code: 18 (self-signed certificate)
```

The connection works, but verification failed: nobody s_client trusts signed this certificate. `s_client` reports and goes on; real clients stop here.

Trust it explicitly and check the name too:

```sh
openssl s_client -connect localhost:4433 -servername localhost \
  -CAfile self.crt -verify_hostname localhost </dev/null 2>/dev/null | grep 'Verify return'
# Verify return code: 0 (ok)

openssl s_client -connect localhost:4433 -CAfile self.crt -verify_hostname example.com \
  </dev/null 2>/dev/null | grep 'Verify return'
# Verify return code: 62 (hostname mismatch)
```

`-servername` sends SNI, the host name the client wants. Always pass it; servers with several sites need it to choose the certificate ([usecase 03](../03-nginx-https/)).

### Connect with curl

```sh
curl https://localhost:4433/
# curl: (60) SSL certificate problem: self-signed certificate

curl --cacert self.crt https://localhost:4433/ | head
curl -k https://localhost:4433/ | head                # -k: skip verification. Never in scripts.
```

`s_server -www` answers with a page describing the TLS session: protocol, cipher, and the ciphers it supports.

### Trust is a file

"Trusted" means: the certificate, or one that signed it, is in the file or directory the client reads. For curl and most programs on Debian that is `/etc/ssl/certs/ca-certificates.crt`, built by `update-ca-certificates` ([usecase 02](../02-local-ca/)). `--cacert` and `-CAfile` replace it for one call.

## Verify

```sh
./verify.sh
```

## Gotchas

- **CN is not checked for host names.** Clients use `subjectAltName` only. A certificate with `CN=www.example.com` and no SAN fails in every current browser.
- **`-noenc` / `-nodes`**: a key with a passphrase makes Nginx ask for it at every start, which blocks unattended restarts.
- **Never `-k` / `--insecure` in scripts.** It turns off the protection TLS exists for.
- `s_client` waits for input. `</dev/null` makes it exit after the handshake.
- OpenSSL 1.1 printed `self signed certificate`, OpenSSL 3 prints `self-signed certificate`. Match error text loosely in scripts.

## Try next

- `openssl s_client -connect localhost:4433 -tls1_2 </dev/null | grep -E 'Protocol|Cipher'`, then `-tls1_3`.
- Make a certificate without `-addext` and connect with `-verify_hostname localhost`. Which return code?
- From a machine with internet: `openssl s_client -connect example.com:443 -servername example.com -showcerts </dev/null` and count the certificates.

## Clean up

```sh
docker compose down
```
