# Lab 02 — Incomplete Chain

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Scenario

`www.example.test` works on the admin's laptop. The admin imported both the company root **and** the intermediate into the laptop's trust store a long time ago. Every new machine, which gets only the root, fails:

```
$ curl --cacert /root/ca/root.crt https://www.example.test/
curl: (60) SSL certificate problem: unable to get local issuer certificate
```

The certificate is not expired, and the names are right.

## Start

```sh
docker compose up -d --build
./verify.sh       # fails
docker compose exec box bash
```

## Your task

Make `./verify.sh` pass: a client that trusts **only the root** connects to both names.

Constraints:

1. Clients get the root only. Do not hand out the intermediate.
2. Fix the files here, then `docker compose up -d --build`.

## Useful commands

```sh
openssl s_client -connect 127.0.0.1:443 -servername www.example.test -CAfile /root/ca/root.crt </dev/null 2>/dev/null \
  | grep -E '^ *[0-9] s:|i:|Verify return'
ls -l /etc/nginx/tls/ /root/ca/
grep -c 'BEGIN CERTIFICATE' /etc/nginx/tls/*.pem /etc/nginx/tls/*.crt
grep ssl_certificate /etc/nginx/conf.d/site.conf
```

## Hints

<details><summary>Hint 1</summary>

Count the certificates the server sends (`-showcerts`, or the numbered `s:` / `i:` lines). The client has the root. Which certificate does it need to get from the server's certificate to the root?

</details>

<details><summary>Hint 2</summary>

`make-certs.sh` already builds a file with more than one certificate in it. Which file does Nginx use?

</details>

Solution: [SOLUTION.md](SOLUTION.md)
