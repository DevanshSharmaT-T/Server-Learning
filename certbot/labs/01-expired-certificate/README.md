# Lab 01 — Expired Certificate

**Level:** 🟢 Beginner · **Time:** ~15 min

## Scenario

The internal site `www.example.test` gets its certificate from the company's private CA. A new environment was set up from the runbook script `bin/make-certs.sh`. Every client refuses it:

```
$ curl --cacert /root/ca/root.crt https://www.example.test/
curl: (60) SSL certificate problem: certificate has expired
```

Nginx itself started without a complaint.

## Start

```sh
docker compose up -d --build
./verify.sh       # fails
docker compose exec box bash
```

## Your task

Make `./verify.sh` pass: both names work over HTTPS, trusting only the root CA, and the certificate is valid for at least another week.

Constraints:

1. Keep the CA structure: the server certificate is signed by the intermediate.
2. Fix the files here (`bin/make-certs.sh`, ...), then `docker compose up -d --build`.

## Useful commands

```sh
R='--resolve www.example.test:443:127.0.0.1 --resolve example.test:443:127.0.0.1'
curl -v --cacert /root/ca/root.crt $R https://www.example.test/ 2>&1 | grep -iE 'expire|start date|problem'
openssl x509 -in /etc/nginx/tls/www.crt -noout -dates
openssl verify -CAfile /root/ca/root.crt -untrusted /root/ca/intermediate.crt /etc/nginx/tls/www.crt
date -u
```

## Hints

<details><summary>Hint 1</summary>

`openssl x509 -noout -dates` prints `notBefore` and `notAfter`. Compare with `date -u`. Which line of `make-certs.sh` decides those dates?

</details>

<details><summary>Hint 2</summary>

`-not_before` / `-not_after` fix the dates to absolute values. Usecase 02 uses `-days 90` instead: "from now on, for 90 days".

</details>

<details><summary>Hint 3</summary>

Nginx does not check expiry when it loads a certificate. Only clients do. That is why nothing failed at start, and why monitoring must look at the **served** certificate.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
