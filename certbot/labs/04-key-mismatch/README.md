# Lab 04 — Key Does Not Match the Certificate

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Scenario

A security review asked for "fresh keys in production". Someone added two lines to `bin/make-certs.sh`. Since then Nginx does not start:

```
$ docker compose logs box
...
nginx: [emerg] SSL_CTX_use_PrivateKey("/etc/nginx/tls/www.key") failed (SSL: ... key values mismatch)
nginx exited with status 1. The container stays up so you can look around.
```

## Start

```sh
docker compose up -d --build
./verify.sh       # fails
docker compose exec box bash
```

## Your task

Make `./verify.sh` pass: Nginx runs, both names work over HTTPS, and the key is readable by root only.

Constraints:

1. The server key is created fresh on every build. Do not copy a key into the image.
2. Fix the files here, then `docker compose up -d --build`.

## Useful commands

```sh
nginx -t
openssl x509 -in /etc/nginx/tls/www.crt -noout -pubkey | sha256sum
openssl pkey -in /etc/nginx/tls/www.key -pubout | sha256sum
openssl req -in /root/ca/www.csr -noout -pubkey | sha256sum
ls -l --time-style=full-iso /root/ca/
```

## Hints

<details><summary>Hint 1</summary>

A certificate contains a **public** key. The private key must be its other half. Compare the three hashes above.

</details>

<details><summary>Hint 2</summary>

Read `bin/make-certs.sh` from top to bottom and note when `www.key` is written, and when it is used.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
