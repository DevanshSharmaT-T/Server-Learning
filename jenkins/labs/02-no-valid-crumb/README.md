# Lab 02 — No Valid Crumb

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Scenario

The release team starts releases with `./trigger.sh`. It has worked "for years". After Jenkins was moved to a new, up-to-date server, the script fails:

```
curl: (22) The requested URL returned error: 403
```

The release team asks you to "just turn off that CSRF thing" for the weekend release.

## Start

```sh
docker compose up -d --build
./trigger.sh          # 403
./verify.sh           # fails
```

## Your task

Make `./verify.sh` pass: `./trigger.sh` must start a build of the `release` job, and that build must succeed.

Constraints:

1. CSRF protection stays **on**. Do not change `casc/jenkins.yaml` or any security setting.
2. Do not use the script console.
3. Change only `trigger.sh` (and, if you choose, create something in the Jenkins UI for it).

## Useful commands

```sh
cat trigger.sh
# See the full error page instead of just "403":
curl -s -u admin:admin -X POST http://localhost:8080/job/release/build | head -20
curl -s -u admin:admin http://localhost:8080/crumbIssuer/api/json
curl -sv -u admin:admin http://localhost:8080/crumbIssuer/api/json 2>&1 | grep -i set-cookie
```

## Hints

<details><summary>Hint 1</summary>

Remove `-f` from the second `curl` in `trigger.sh` (or run it by hand) to see the error page. It says `No valid crumb was included in the request`. But the script **does** send a crumb. Why would Jenkins consider it invalid?

</details>

<details><summary>Hint 2</summary>

Look at the response headers of the crumb request: Jenkins sets a session cookie (`JSESSIONID...`). The crumb is valid only together with that session. Each `curl` call is a new session unless you keep cookies.

</details>

<details><summary>Hint 3</summary>

Two fixes are possible. Either store the cookie from the crumb request (`curl -c <file>`) and send it with the POST (`curl -b <file>`). Or log in to the UI, create an API token for the user (user menu > **Security** > **API Token**), and use the token instead of the password: requests with an API token need no crumb at all.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
