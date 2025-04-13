# Certificate anatomy

## Reading a certificate

```sh
openssl x509 -in cert.pem -noout -text
openssl x509 -in cert.pem -noout -subject -issuer -dates -serial -ext subjectAltName
```

From a running server:

```sh
openssl s_client -connect example.com:443 -servername example.com </dev/null 2>/dev/null \
  | openssl x509 -noout -subject -issuer -dates -ext subjectAltName
```

## Fields

| Field | Example | Notes |
| --- | --- | --- |
| Version | `3 (0x2)` | Always v3 today; extensions need it |
| Serial Number | `4f:a3:...` | Unique per issuer. Used in revocation lists. |
| Signature Algorithm | `ecdsa-with-SHA256` | How the **issuer** signed this certificate |
| Issuer | `CN = Learn Intermediate CA` | Who signed it. Must equal the next certificate's Subject. |
| Validity | `Not Before`, `Not After` | UTC. Checked by clients, not by servers. |
| Subject | `CN = www.example.test` | A label. **Not** used for host name checks. |
| Subject Public Key Info | `id-ecPublicKey, 256 bit` | The public key; must match the private key |

## Extensions

| Extension | Server certificate | CA certificate |
| --- | --- | --- |
| `subjectAltName` | `DNS:www.example.test, DNS:example.test`. **The** list of names. | Usually absent |
| `basicConstraints` | `CA:FALSE` | `CA:TRUE`, optional `pathlen:N` (how many CAs may follow below) |
| `keyUsage` | `digitalSignature` (plus `keyEncipherment` for RSA) | `keyCertSign, cRLSign` |
| `extendedKeyUsage` | `serverAuth` (TLS server), `clientAuth` (mTLS client) | Usually absent |
| `subjectKeyIdentifier` | Hash of this certificate's public key | Same |
| `authorityKeyIdentifier` | The issuer's `subjectKeyIdentifier` | Same; helps path building |
| `authorityInfoAccess` | URL of the issuer's certificate (and formerly OCSP) | |
| `crlDistributionPoints` | Where the revocation list is | |

`critical` on an extension means: a client that does not understand it must reject the certificate.

Wildcards: `DNS:*.example.com` matches exactly one label (`a.example.com`), not the bare `example.com` and not `a.b.example.com`.

## File formats

| Format | Looks like | Typical names | Convert |
| --- | --- | --- | --- |
| **PEM** | `-----BEGIN CERTIFICATE-----` + Base64 | `.pem`, `.crt`, `.cer`, `.key` | Native on Linux |
| **DER** | Binary | `.der`, `.cer` | `openssl x509 -in c.pem -outform DER -out c.der` |
| **PKCS#12** | Binary, key + certificate + chain, password-protected | `.p12`, `.pfx` | `openssl pkcs12 -export -inkey k.pem -in fullchain.pem -out bundle.p12` |
| **CSR** | `-----BEGIN CERTIFICATE REQUEST-----` | `.csr` | `openssl req -in r.csr -noout -text` |

File extensions are habits, not formats. `head -1` tells you what a file is.

Private keys in PEM:

| Header | Format |
| --- | --- |
| `BEGIN PRIVATE KEY` | PKCS#8, any algorithm (what OpenSSL 3 writes) |
| `BEGIN EC PRIVATE KEY` / `BEGIN RSA PRIVATE KEY` | Older algorithm-specific formats |
| `BEGIN ENCRYPTED PRIVATE KEY` | PKCS#8 with a passphrase. Servers cannot start unattended. |

## Certbot's directory

```
/etc/letsencrypt/
├── accounts/                       ACME account keys, per server
├── archive/www.example.com/        every version: cert1.pem, cert2.pem, ...
├── live/www.example.com/           symlinks to the newest version
│   ├── cert.pem                    server certificate
│   ├── chain.pem                   intermediate(s)
│   ├── fullchain.pem               cert.pem + chain.pem   ← ssl_certificate
│   ├── privkey.pem                 private key            ← ssl_certificate_key
│   └── README
├── renewal/www.example.com.conf    how to renew this certificate
├── renewal-hooks/{pre,deploy,post}/ scripts run around renewals
└── cli.ini                         defaults for every certbot call (Debian)
```

Always point servers at `live/`. Back up the whole `/etc/letsencrypt` (it contains private keys; protect the backup).

## The renewal config

```ini
# /etc/letsencrypt/renewal/www.example.test.conf (shortened)
version = 4.0.0
archive_dir = /etc/letsencrypt/archive/www.example.test
cert = /etc/letsencrypt/live/www.example.test/cert.pem
privkey = /etc/letsencrypt/live/www.example.test/privkey.pem
chain = /etc/letsencrypt/live/www.example.test/chain.pem
fullchain = /etc/letsencrypt/live/www.example.test/fullchain.pem

[renewalparams]
account = 0123abcd...
authenticator = webroot
webroot_path = /var/www/acme,
server = https://pebble:14000/dir
key_type = ecdsa
[[webroot_map]]
www.example.test = /var/www/acme
```

Everything `certbot renew` needs is in this file. It is written by Certbot: prefer re-running `certbot certonly` / `certbot reconfigure` with new options over editing it by hand.
