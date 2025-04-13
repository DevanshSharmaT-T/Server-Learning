# Lab 03 — Hostname Mismatch

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Scenario

`https://example.test` works. `https://www.example.test` on the same server does not:

```
$ curl --cacert /root/ca/root.crt https://www.example.test/
curl: (60) SSL: no alternative certificate subject name matches target host name 'www.example.test'
```

The colleague who made the certificate says: "But the certificate **is** for `www.example.test`, look:"

```
$ openssl x509 -in /etc/nginx/tls/www.crt -noout -subject
subject=CN = www.example.test
```

## Start

```sh
docker compose up -d --build
./verify.sh       # fails
docker compose exec box bash
```

## Your task

Make `./verify.sh` pass: `www.example.test` and `example.test` both work, trusting only the root CA.

Fix the files here, then `docker compose up -d --build`.

## Useful commands

```sh
openssl x509 -in /etc/nginx/tls/www.crt -noout -subject -ext subjectAltName
openssl s_client -connect 127.0.0.1:443 -servername www.example.test -CAfile /root/ca/root.crt \
  -verify_hostname www.example.test </dev/null 2>/dev/null | grep 'Verify return'
cat /etc/learn/server.ext
```

## Hints

<details><summary>Hint 1</summary>

Which field do clients check against the host name: the subject's CN, or the Subject Alternative Name?

</details>

<details><summary>Hint 2</summary>

`subjectAltName` comes from an extension file, not from `-subj`.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
