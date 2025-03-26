# Solution — Lab 05

## Root cause

The console of `python-check` (and `docker version` in the container) shows:

```
Cannot connect to the Docker daemon at tcp://docker:2375. Is the docker daemon running?
```

The daemon **is** running, just not on that port. The `docker:dind` image with `DOCKER_TLS_CERTDIR=/certs` generates certificates and listens **with TLS on port 2376**. Port 2375 is the conventional port for **unencrypted** Docker, which dind only opens when TLS is turned off. Its log confirms:

```
API listen on [::]:2376
```

Fixing only the port leads to the second half of the bug:

```
Client sent an HTTP request to an HTTPS server.
```

The Docker CLI uses TLS only when `DOCKER_TLS_VERIFY` is set, and it then needs a CA certificate to check the server and a client certificate to identify itself, from `DOCKER_CERT_PATH`. The "simplified" compose file dropped both variables and the `docker-certs` volume that carries the certificates from dind to Jenkins.

## Fix

```diff
   jenkins:
     environment:
       JENKINS_ADMIN_PASSWORD: admin
-      DOCKER_HOST: tcp://docker:2375
+      DOCKER_HOST: tcp://docker:2376
+      DOCKER_CERT_PATH: /certs/client
+      DOCKER_TLS_VERIFY: "1"
     volumes:
       - jenkins_home:/var/jenkins_home
+      - docker-certs:/certs/client:ro
       - ./casc:/var/jenkins_conf:ro
```

```sh
docker compose up -d
docker compose exec jenkins docker version     # Client and Server
./verify.sh
```

The client certificates live in the shared `docker-certs` volume: dind writes `ca.pem`, `cert.pem` and `key.pem` into `/certs/client` on start, and Jenkins reads them from the same volume, read-only.

## Lesson

- `Cannot connect to the Docker daemon at <address>` means the client could not open a connection to **that address**. Check the address before the daemon: `DOCKER_HOST`, the port the daemon logs as `API listen on`, and the network.
- **2375 = plain, 2376 = TLS.** A Docker API on 2375 without TLS, reachable from a network, gives anyone root on that machine. Keep TLS, and never publish either port on the host.
- A remote Docker client over TLS needs three things together: `DOCKER_HOST` with port 2376, `DOCKER_TLS_VERIFY=1`, and `DOCKER_CERT_PATH` pointing at mounted client certificates.
- **Mounting `/var/run/docker.sock` is not a fix**: it hands every pipeline author root on the host. If you need Docker in builds, use dind with TLS (as here), Docker on dedicated agents, rootless Docker, or Kubernetes agents.
