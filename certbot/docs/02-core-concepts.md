# Core concepts

## What TLS gives you

| Property | Means | Provided by |
| --- | --- | --- |
| **Encryption** | Nobody on the path can read the traffic | Session keys agreed in the handshake |
| **Integrity** | Nobody can change it unnoticed | Authenticated encryption |
| **Authentication** | You talk to `example.com`, not someone pretending | **The certificate** |

Encryption without authentication is worth little: an attacker in the middle simply terminates TLS with their own key. Everything in this section is about the third row.

## Key pair and certificate

- The **private key** stays on the server. Whoever has it can be the server.
- The **public key** is inside the certificate, which is public.
- A **certificate** binds a public key to names (`www.example.com`) for a time window, signed by an **issuer**.

In the handshake, the server sends its certificate and proves it has the matching private key. The client checks the certificate. Mismatched pairs are [Lab 04](../labs/04-key-mismatch/).

## Chain of trust

```
 Root CA          in the client's trust store (shipped with the OS or browser)
   └─ signs
      Intermediate CA   sent by the server
         └─ signs
            Server certificate   sent by the server
```

The client builds a path from the server certificate to a root it already trusts:

1. Each signature checks out with the issuer's public key.
2. Every certificate is inside its validity window **now** ([Lab 01](../labs/01-expired-certificate/)).
3. The CAs are allowed to sign (`basicConstraints CA:TRUE`, path length).
4. The host name the client wanted is in the server certificate's **Subject Alternative Name** ([Lab 03](../labs/03-hostname-mismatch/)).

The server sends its certificate **and** the intermediates; the client has the root. A missing intermediate is [Lab 02](../labs/02-incomplete-chain/). You build this whole chain yourself in [usecase 02](../usecases/02-local-ca/).

## Trust stores

A trust store is a list of root certificates. On Debian, `ca-certificates` builds `/etc/ssl/certs/ca-certificates.crt` from Mozilla's list plus anything in `/usr/local/share/ca-certificates/*.crt` (`update-ca-certificates`). curl, `wget`, Python's `requests` on Debian and most programs read it. Java, Firefox, Node.js and some language runtimes may use their own.

"Self-signed" means the certificate is its own root. It is only trusted by clients that were explicitly given it.

## Public CA, private CA, self-signed

| | Trusted by | Use for |
| --- | --- | --- |
| Public CA (Let's Encrypt, ...) | Every browser and OS | Anything reachable by people you do not control |
| Private CA ([usecase 02](../usecases/02-local-ca/)) | Machines you install its root on | Internal services, mTLS between your servers |
| Self-signed ([usecase 01](../usecases/01-openssl-basics/)) | Only clients told to trust that exact certificate | Tests, one-off tools |

## SNI

One IP can host many HTTPS sites. The certificate is sent before any HTTP request, so the client puts the host name into the TLS handshake itself: **Server Name Indication**. The server picks the certificate by it ([usecase 03](../usecases/03-nginx-https/)). Test tools need it explicitly: `openssl s_client -servername`, `curl --resolve`.

## ACME

**ACME** (RFC 8555) is the protocol Let's Encrypt invented to automate issuance. Other CAs and Pebble speak it too. Certbot is an ACME client.

```
 client                                   CA
   │ 1. account: new key pair, register ──>│
   │ 2. order for www.example.com ────────>│
   │<── 3. authorization + challenges ─────│
   │ 4. publish proof (file or DNS record) │
   │ 5. "ready" ──────────────────────────>│
   │                                       │ 6. CA checks the proof from outside
   │ 7. finalize: CSR with a new key ─────>│
   │<── 8. certificate + chain ────────────│
```

| Term | Is |
| --- | --- |
| **Account** | A key pair the CA knows you by. Certbot keeps it in `/etc/letsencrypt/accounts/`. |
| **Order** | A request for one certificate with a list of names |
| **Authorization** | "Prove you control this name", one per name |
| **Challenge** | A way to prove it. You complete one per authorization. |
| **Finalize** | Sending the CSR once every authorization is valid |

### Challenge types

| Type | Proof | Port / access | Wildcards |
| --- | --- | --- | --- |
| **HTTP-01** | File at `http://<name>/.well-known/acme-challenge/<token>` | Port 80 from the internet | No |
| **DNS-01** | TXT record `_acme-challenge.<name>` | Write access to DNS | Yes |
| **TLS-ALPN-01** | Special certificate on port 443 during validation | Port 443 | No |

HTTP-01 is [usecase 04](../usecases/04-certbot-http01/), DNS-01 [usecase 05](../usecases/05-certbot-dns01/). Certbot does not ship a TLS-ALPN-01 authenticator; servers with built-in ACME (Caddy, Traefik) use it.

## Lifetimes and renewal

Let's Encrypt certificates live 90 days, and the CA/Browser Forum has agreed to shorten maximum lifetimes for all public CAs over the coming years. Short lifetimes only work with automation: Certbot's renewal timer checks twice a day and renews when the certificate is due ([usecase 06](../usecases/06-renewal/)).

## Revocation

A certificate can be **revoked** before it expires, for example after a key leak (`certbot revoke`). How clients learn about it (OCSP, CRLs, browser-specific lists) has changed over the years and differs per client; Let's Encrypt has ended OCSP in favour of CRLs. For you as an operator: revoke after a key compromise, then issue a new certificate with a **new** key.
