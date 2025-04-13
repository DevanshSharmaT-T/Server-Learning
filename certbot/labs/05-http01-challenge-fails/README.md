# Lab 05 — HTTP-01 Challenge Fails

**Level:** 🔴 Advanced · **Time:** ~25 min

## Scenario

Same setup as [usecase 04](../../usecases/04-certbot-http01/): Pebble, Nginx, Certbot with `--webroot`. A colleague "tidied up" the Nginx config. Now Certbot gets no certificate, and HTTPS stays off:

```
$ docker compose logs box
...
Certbot failed to authenticate some domains (authenticator: webroot). The Certificate Authority reported these problems:
  Domain: www.example.test
  Type:   unauthorized
  Detail: ... 404 ...

Hint: The Certificate Authority failed to download the temporary challenge files created by Certbot. ...
no certificate for www.example.test, HTTPS stays off. Details: /var/log/letsencrypt/letsencrypt.log
```

(Pebble words the `Detail:` line differently from Let's Encrypt.)

## Start

```sh
docker compose up -d --build
./verify.sh       # fails
docker compose exec box bash
```

## Your task

Make `./verify.sh` pass: Certbot gets the certificate on start, and HTTPS serves it.

Constraints:

1. Keep `--webroot -w /var/www/acme` in `bin/start.sh`.
2. Fix the files here, then `docker compose up -d --build`. The box asks Pebble again on every fresh start.

## Useful commands

```sh
mkdir -p /var/www/acme/.well-known/acme-challenge
echo ok > /var/www/acme/.well-known/acme-challenge/test
curl -i -H 'Host: www.example.test' http://127.0.0.1/.well-known/acme-challenge/test
tail -5 /var/log/nginx/error.log
grep -A3 'acme-challenge' /etc/nginx/conf.d/acme.conf
```

Try again without rebuilding (after editing `/etc/nginx/conf.d/acme.conf` inside, and `nginx -s reload`):

```sh
certbot certonly --webroot -w /var/www/acme -d www.example.test \
  --server https://pebble:14000/dir --agree-tos --register-unsafely-without-email -n
```

Edits inside the container are lost on `docker compose down`. Once it works, make the same change in `nginx/acme.conf` here and rebuild.

## Hints

<details><summary>Hint 1</summary>

Put a test file where Certbot puts its files, and request it the way the CA does. 200 or 404?

</details>

<details><summary>Hint 2</summary>

Nginx logs the full path it tried in `/var/log/nginx/error.log`: `open() "..." failed (2: No such file or directory)`. Compare it with where the file really is.

</details>

<details><summary>Hint 3</summary>

`root` appends the **whole** request URI to the directory. `alias` replaces the part matched by the `location`.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
