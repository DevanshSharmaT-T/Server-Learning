# Lab 05 — Cannot Connect to Docker

**Level:** 🔴 Advanced · **Time:** ~25 min

## Scenario

A team wants to run their Python checks in containers, like [usecase 07](../../usecases/07-docker-agents/). They copied the setup "from the wiki" and "simplified it a bit". The `docker` service is up and healthy, the Docker CLI is in the Jenkins image, yet every build of `python-check` fails before the first step.

Someone suggests mounting `/var/run/docker.sock` from the host "like everyone does".

## Start

```sh
docker compose up -d --build
./verify.sh       # fails
```

Log in at http://localhost:8080 as `admin` / `admin`, run `python-check`, read the console.

## Your task

Make `./verify.sh` pass: `docker version` works inside the Jenkins container, and `python-check` succeeds.

Constraints:

1. Do not mount `/var/run/docker.sock` into any container.
2. Keep TLS on the `docker` service (`DOCKER_TLS_CERTDIR: /certs` stays).
3. Do not make the `jenkins` service privileged.
4. Change only `docker-compose.yml`.

Apply changes with `docker compose up -d` (it recreates `jenkins` when its settings change).

## Useful commands

```sh
docker compose exec jenkins docker version
docker compose exec jenkins env | grep DOCKER
docker compose exec docker ls /certs/client
docker compose logs docker | grep -i 'API listen'
```

## Hints

<details><summary>Hint 1</summary>

The error names an address. Check on which port the `docker` service actually listens: its log has an `API listen on ...` line. With `DOCKER_TLS_CERTDIR` set, which port does dind use?

</details>

<details><summary>Hint 2</summary>

Fix the port and run `docker version` again: now the client speaks plain HTTP to a TLS server. The Docker CLI uses TLS only when told to, and it needs the client certificates. Where does dind write them, and can the `jenkins` container see that directory?

</details>

<details><summary>Hint 3</summary>

On the `jenkins` service: `DOCKER_HOST: tcp://docker:2376`, plus `DOCKER_TLS_VERIFY: "1"` and `DOCKER_CERT_PATH: /certs/client` in `environment:`, and `- docker-certs:/certs/client:ro` in `volumes:`.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
