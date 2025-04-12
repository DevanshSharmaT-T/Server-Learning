# Solution — Lab 03

## Root cause

```
# openssl x509 -in /etc/nginx/tls/www.crt -noout -subject -ext subjectAltName
subject=CN = www.example.test
X509v3 Subject Alternative Name:
    DNS:example.test
```

The **subject CN** says `www.example.test`, but clients do not look at it. When a certificate has a Subject Alternative Name extension, RFC 6125 has clients use only the SAN, and current browsers ignore CN completely. The SAN lists `example.test` only, from `ext/server.ext`:

```
subjectAltName         = DNS:example.test
```

```
# openssl s_client ... -verify_hostname www.example.test
Verify return code: 62 (hostname mismatch)
```

## Fix

```diff
 # ext/server.ext
-subjectAltName         = DNS:example.test
+subjectAltName         = DNS:www.example.test, DNS:example.test
```

```sh
docker compose up -d --build
./verify.sh
```

## Lesson

- **SAN is the list of names.** Put every name in it, including the one in CN. CN is a label for humans.
- `www.example.test` and `example.test` are different names. So are `example.test` and `*.example.test` ([usecase 05](../../usecases/05-certbot-dns01/)).
- Check before deploying: `openssl x509 -noout -ext subjectAltName`, or `openssl s_client -verify_hostname <name>`.
- Certbot builds the SAN from every `-d`. Adding a name later means `--expand` or a new certificate.
