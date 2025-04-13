# Solution — Lab 02

## Root cause

Nginx sends the server certificate alone:

```nginx
ssl_certificate     /etc/nginx/tls/www.crt;
```

```
# openssl s_client ... -CAfile /root/ca/root.crt
Certificate chain
 0 s:CN = www.example.test
   i:CN = Learn Intermediate CA
...
Verify return code: 20 (unable to get local issuer certificate)
```

(Exact layout varies between OpenSSL versions.)

The client has `Learn Root CA`. The server certificate is signed by `Learn Intermediate CA`, which the client has never seen, so there is no path to the root. The laptop worked because its trust store happened to contain the intermediate.

Browsers make this worse to debug: some fetch missing intermediates by themselves (from the AIA URL in the certificate, when it has one) or remember them from other sites. The same server then works in one browser and fails in curl, Python, Java, or on phones.

## Fix

```diff
 # nginx/site.conf
-    ssl_certificate     /etc/nginx/tls/www.crt;
+    # Server certificate first, then the intermediate. The root is not sent:
+    # clients must already have it.
+    ssl_certificate     /etc/nginx/tls/www.fullchain.pem;
```

```sh
docker compose up -d --build
./verify.sh
```

## Lesson

- **Always serve the full chain**: server certificate, then intermediates, in order. Certbot's `fullchain.pem` is exactly that; `cert.pem` alone is this bug.
- Do not send the root. Clients ignore it at best; it only adds bytes to every handshake.
- Test with a client that has nothing cached: `openssl s_client -CAfile <root>` or `curl`, not your daily browser.
- Some servers take the chain in a separate setting (Apache before 2.4.8: `SSLCertificateChainFile`). Nginx and HAProxy want one file.
