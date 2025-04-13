# Solution — Lab 01

## Root cause

The server certificate was issued with fixed dates from the runbook:

```sh
openssl x509 -req ... \
  -not_before 20240101000000Z -not_after 20240331000000Z \
  ...
```

```
# openssl x509 -in /etc/nginx/tls/www.crt -noout -dates
notBefore=Jan  1 00:00:00 2024 GMT
notAfter=Mar 31 00:00:00 2024 GMT
# openssl verify -CAfile /root/ca/root.crt -untrusted /root/ca/intermediate.crt /etc/nginx/tls/www.crt
CN = www.example.test
error 10 at 0 depth lookup: certificate has expired
error /etc/nginx/tls/www.crt: verification failed
```

(Exact wording varies between OpenSSL versions.)

The signature, the chain and the names are all fine. Only the validity window is in the past. The CA happily signs it: OpenSSL does not stop you from issuing an already-expired certificate, and Nginx does not check dates when it loads one.

## Fix

```diff
 # bin/make-certs.sh
 openssl x509 -req -in www.csr -CA intermediate.crt -CAkey intermediate.key -CAcreateserial \
-  -not_before 20240101000000Z -not_after 20240331000000Z \
+  -days 90 \
   -extfile /etc/learn/server.ext -out www.crt
```

Remove the comment about the runbook dates too.

```sh
docker compose up -d --build
./verify.sh
```

The container is recreated, so the CA is new as well. On a real server you would keep the CA and only issue a new server certificate, then `nginx -s reload`.

## Lesson

- Expiry is checked **by the client**, at connection time. A server happily serves an expired certificate for years.
- Relative validity (`-days`) for issuing; absolute dates (`-not_before` / `-not_after`) only for special cases like tests.
- Monitor what is served, from outside, with a margin:

  ```sh
  openssl s_client -connect www.example.test:443 -servername www.example.test </dev/null 2>/dev/null \
    | openssl x509 -noout -checkend $((21*24*3600)) || echo "expires within 21 days"
  ```

- Clock skew causes the mirror problem: a client whose clock is behind sees `certificate is not yet valid` for a certificate issued a minute ago.
- The cure for "we forgot to renew" is automation: ACME and Certbot ([usecase 06](../../usecases/06-renewal/)).
