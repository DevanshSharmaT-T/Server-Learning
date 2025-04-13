# Solution — Lab 04

## Root cause

```sh
# 3. Server certificate ...
newkey www.key
openssl req -new -key www.key ... -out www.csr
openssl x509 -req -in www.csr ... -out www.crt

# Never ship the key the test run used: give the server a fresh one.
newkey www.key
```

The certificate was signed for the first key. The second `newkey` overwrote `www.key` afterwards. Certificate and key no longer belong together:

```
# openssl x509 -in /etc/nginx/tls/www.crt -noout -pubkey | sha256sum
3b1f...  -
# openssl pkey -in /etc/nginx/tls/www.key -pubout | sha256sum
9c40...  -
```

Nginx checks that when it loads the files and refuses to start: `SSL_CTX_use_PrivateKey(...) failed (... key values mismatch)`. (Exact wording varies between OpenSSL versions.) Usefully loud: a server that started anyway could not complete a single handshake.

The key **was** fresh already. Each build runs `make-certs.sh` in a new container and creates a new key before signing. "Fresh key" means: new key, then a **new certificate for it**.

## Fix

Remove the extra key:

```diff
 # bin/make-certs.sh
-# Never ship the key the test run used: give the server a fresh one.
-newkey www.key
-
 # Nginx wants the server certificate first, then the intermediate.
```

```sh
docker compose up -d --build
./verify.sh
```

## Lesson

- Key, CSR and certificate are one set. A new key needs a new CSR and a new certificate.
- Check a pair before reloading:

  ```sh
  [ "$(openssl x509 -in cert.pem -noout -pubkey)" = "$(openssl pkey -in key.pem -pubout)" ] && echo match
  ```

- The same error appears when `fullchain.pem` starts with the intermediate instead of the server certificate: Nginx compares the key with the **first** certificate in the file.
- Certbot keeps key and certificate together in `live/<name>/`. Copying `privkey.pem` from one renewal and `fullchain.pem` from another produces this error.
