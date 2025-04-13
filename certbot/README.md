# Certbot and TLS

> Certificates for HTTPS: what they are, how to make and check them with OpenSSL, and how Certbot gets and renews them from Let's Encrypt automatically.

## What is it?

**TLS** is the "S" in HTTPS. It encrypts traffic and, through a **certificate**, proves to the client that it talks to the real `example.com`. A certificate is a public key plus a list of names and a validity window, signed by a **certificate authority** (CA) the client already trusts.

**OpenSSL** is the toolbox every Linux server has: it makes keys, certificates and a whole private CA, and it is the best debugger for TLS problems (`openssl s_client`).

**Let's Encrypt** is a free, automated, public CA. You prove control of a domain through the **ACME** protocol and get a certificate every browser trusts, valid for 90 days.

**Certbot** is the ACME client from the EFF: it talks to Let's Encrypt, places the proof, stores the certificate in `/etc/letsencrypt/live/`, and renews it before it expires.

This section uses `debian:13` with the distribution's OpenSSL 3.5, Nginx and Certbot 4.0. Instead of the real Let's Encrypt, the Certbot usecases talk to **Pebble**, Let's Encrypt's own ACME test server, running in a container next to the server: same protocol, same commands, no domain needed. [Going live](docs/06-going-live.md) lists what changes on a real server.

## Why learn it?

- **Every public server needs HTTPS.** Browsers mark plain HTTP as "Not secure", and many features only work over HTTPS.
- **Expired certificates are one of the most common outages**, and among the most avoidable ([Lab 01](labs/01-expired-certificate/), [usecase 06](usecases/06-renewal/)).
- **TLS errors are cryptic** until you know the five or six usual causes. The [labs](#labs) are exactly those.
- **Private CAs** secure internal services and service-to-service traffic ([usecase 02](usecases/02-local-ca/)).
- The concepts carry over to every ACME client: Caddy, Traefik, cert-manager in Kubernetes, `acme.sh`.

## When NOT to use it

- **Caddy or Traefik in front?** They get and renew certificates themselves ([Caddy](../caddy/), [Traefik](../traefik/)). Running Certbot as well is duplicate work.
- **Kubernetes**: use cert-manager, which speaks ACME natively.
- **Managed load balancers and CDNs** (cloud load balancers, Cloudflare) usually issue certificates for you.
- **A private CA in production**: hand-made OpenSSL CAs (as in usecase 02) are for learning and small setups. Use a tool built for it (step-ca, HashiCorp Vault, a cloud private CA) when many machines depend on it.

New to containers? Start with [docker/](../docker/). Nginx basics: [nginx/](../nginx/).

## How this section runs

Every setup builds one Debian image and starts a container named `box`, the "server". No port is published; you work inside:

```sh
cd usecases/04-certbot-http01
docker compose up -d --build
docker compose exec box bash
```

The Certbot setups add `pebble` (the CA), `certgen` (a one-shot job making Pebble's own HTTPS certificate) and, for DNS-01, `challtestsrv` (a DNS server with an API). See [Install](docs/01-install.md).

## 5-minute quick start

```sh
docker compose -f usecases/04-certbot-http01/docker-compose.yml up -d --build
docker compose -f usecases/04-certbot-http01/docker-compose.yml exec box bash
```

Inside:

```sh
certbot certificates                                   # the certificate Certbot got from Pebble
ls -l /etc/letsencrypt/live/www.example.test/
openssl x509 -in /etc/letsencrypt/live/www.example.test/cert.pem -noout -issuer -dates -ext subjectAltName
curl -s --cacert /tls/pebble.crt https://pebble:15000/roots/0 > /root/pebble-root.pem
curl --cacert /root/pebble-root.pem --resolve www.example.test:443:127.0.0.1 https://www.example.test/
```

## Learning path

| Step | Read / run | Level |
| --- | --- | --- |
| 1 | [Install](docs/01-install.md) | 🟢 |
| 2 | [Core concepts](docs/02-core-concepts.md) | 🟢 |
| 3 | [Usecase 01 — OpenSSL basics](usecases/01-openssl-basics/) | 🟢 |
| 4 | [Certificate anatomy](docs/03-certificate-anatomy.md) | 🟢 |
| 5 | [Lab 01 — Expired certificate](labs/01-expired-certificate/) | 🟢 |
| 6 | [Usecase 02 — A local CA](usecases/02-local-ca/) | 🟡 |
| 7 | [Lab 02 — Incomplete chain](labs/02-incomplete-chain/) | 🟡 |
| 8 | [Lab 03 — Hostname mismatch](labs/03-hostname-mismatch/) | 🟡 |
| 9 | [Usecase 03 — Nginx HTTPS: several sites, one IP](usecases/03-nginx-https/) | 🟡 |
| 10 | [Lab 04 — Key does not match the certificate](labs/04-key-mismatch/) | 🟡 |
| 11 | [Usecase 04 — Certbot with HTTP-01](usecases/04-certbot-http01/) | 🟡 |
| 12 | [Operations](docs/04-operations.md) | 🟡 |
| 13 | [Lab 05 — HTTP-01 challenge fails](labs/05-http01-challenge-fails/) | 🔴 |
| 14 | [Usecase 05 — Certbot with DNS-01 and a wildcard](usecases/05-certbot-dns01/) | 🔴 |
| 15 | [Usecase 06 — Renewal](usecases/06-renewal/) | 🔴 |
| 16 | [Troubleshooting](docs/05-troubleshooting.md) | 🔴 |
| 17 | [Going live with Let's Encrypt](docs/06-going-live.md) | 🔴 |

## Usecases

| # | Usecase | Level |
| --- | --- | --- |
| 01 | [OpenSSL basics](usecases/01-openssl-basics/) | 🟢 |
| 02 | [A local CA](usecases/02-local-ca/) | 🟡 |
| 03 | [Nginx HTTPS: several sites, one IP](usecases/03-nginx-https/) | 🟡 |
| 04 | [Certbot with HTTP-01](usecases/04-certbot-http01/) | 🟡 |
| 05 | [Certbot with DNS-01 and a wildcard](usecases/05-certbot-dns01/) | 🔴 |
| 06 | [Renewal](usecases/06-renewal/) | 🔴 |

Planned: mutual TLS (client certificates), `certbot --nginx` in depth, EAB and other ACME CAs, OCSP stapling and revocation, PKCS#12 for Java and Windows services.

## Labs

| # | Lab | Level |
| --- | --- | --- |
| 01 | [Expired certificate](labs/01-expired-certificate/) | 🟢 |
| 02 | [Incomplete chain](labs/02-incomplete-chain/) | 🟡 |
| 03 | [Hostname mismatch](labs/03-hostname-mismatch/) | 🟡 |
| 04 | [Key does not match the certificate](labs/04-key-mismatch/) | 🟡 |
| 05 | [HTTP-01 challenge fails](labs/05-http01-challenge-fails/) | 🔴 |

Every image built in this section is named `learn-certbot/...`:

```sh
docker images --filter reference='learn-certbot/*'
docker image rm $(docker images -q --filter reference='learn-certbot/*')
```

The Certbot setups keep Pebble's API certificate in a volume. `docker compose down -v` removes it.

See also: [cheatsheet](cheatsheet.md) · [resources](resources.md)
