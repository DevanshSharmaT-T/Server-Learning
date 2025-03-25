# Lab 01 — CasC Won't Load

**Level:** 🟢 Beginner · **Time:** ~15 min

## Scenario

A teammate "cleaned up" `casc/jenkins.yaml` on Friday and went on holiday. Since the redeploy, Jenkins never becomes ready: the browser shows an error page instead of the login. Someone says that, before Friday, it was also impossible to log in as `admin` after the last config change, "but that was probably caching".

## Start

```sh
docker compose up -d --build
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8080/login    # not 200
./verify.sh                                                             # fails
```

## Your task

Make `./verify.sh` pass:

1. Jenkins starts and shows the system message `Lab 01: Jenkins is configured`.
2. `admin` / `admin` can log in.
3. The password stays out of `jenkins.yaml`: it must still come from the environment variable that `docker-compose.yml` sets. Do not hardcode it.
4. Do not change `docker-compose.yml`.

After every edit of `casc/jenkins.yaml`:

```sh
docker compose restart jenkins
```

## Useful commands

```sh
docker compose logs jenkins | grep -iE 'casc|configurator|unresolved' | head -20
docker compose logs -f jenkins                          # watch a restart
docker compose exec jenkins printenv | grep -i password # what the container has
curl -s -u admin:admin http://localhost:8080/whoAmI/api/json
```

## Hints

<details><summary>Hint 1</summary>

Jenkins logs why Configuration as Code stopped the startup. Search the logs for `ConfiguratorException`. Which attribute does it complain about, and what does it list as valid?

</details>

<details><summary>Hint 2</summary>

Once Jenkins starts, the login still fails. Search the logs for `unresolved variable`. Compare the variable name in `jenkins.yaml` with the one in `docker-compose.yml`.

</details>

<details><summary>Hint 3</summary>

Two one-word fixes in `casc/jenkins.yaml`: `systemMesage` is missing an `s`, and `${ADMIN_PASSWORD}` must be `${JENKINS_ADMIN_PASSWORD}`. Restart after editing.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
