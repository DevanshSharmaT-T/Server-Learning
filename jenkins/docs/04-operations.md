# Operations

## Start, stop, restart

```sh
docker compose up -d
docker compose stop jenkins          # running builds are killed
docker compose restart jenkins
```

Inside Jenkins, from the UI or the API:

| URL (POST) | Effect |
| --- | --- |
| `/safeRestart` | Stop accepting new builds, wait for running builds to finish, then restart |
| `/restart` | Restart now; running builds are interrupted |
| `/quietDown` | "Prepare for shutdown": finish running builds, start no new ones |
| `/cancelQuietDown` | Undo `quietDown` |
| `/configuration-as-code/reload` | Re-apply `jenkins.yaml` without a restart |

A container restarts Jenkins inside the same container. Pipelines survive a restart and continue from their last saved step; freestyle builds do not.

## Logs

| Log | Where |
| --- | --- |
| Controller log (startup, plugins, JCasC, agents) | `docker compose logs -f jenkins`; in the UI **Manage Jenkins** > **System Log** (`/manage/log/all`) |
| A build's console | `/job/<job>/<n>/console`, raw text at `/job/<job>/<n>/consoleText` |
| An agent's connection log | `/computer/<agent>/log` |
| Files | `JENKINS_HOME/jobs/<job>/builds/<n>/log` |

Custom loggers (**System Log** > **Add new log recorder**) capture debug output of a single class, for example `hudson.plugins.sshslaves` when an agent will not connect.

## REST API

Almost every page has an API: add `/api/json` (or `/api/xml`) to its URL.

```sh
AUTH=admin:admin                                   # lab only: use a user + API token
curl -s -u $AUTH http://localhost:8080/api/json
curl -s -u $AUTH 'http://localhost:8080/job/hello-pipeline/lastBuild/api/json?tree=number,result,building'
curl -s -u $AUTH http://localhost:8080/job/hello-pipeline/lastBuild/consoleText
```

| Parameter | Effect |
| --- | --- |
| `tree=jobs[name,color]` | Return only these fields: fast and small. Brackets need `curl -g` |
| `depth=1` | Include nested objects (slow on big servers; prefer `tree`) |
| `pretty=true` | Indented JSON |

### Authentication: API tokens

Scripts should not use a real password. Create an **API token**: click your user name (top right) > **Security** > **API Token** > **Add new Token**. Use it in place of the password:

```sh
curl -u ci-bot:11a2b3c4d5e6f7... -X POST http://localhost:8080/job/release/build
```

Requests authenticated with an API token **do not need a CSRF crumb**. Tokens can be revoked one by one and show when they were last used.

### CSRF crumbs

`POST` requests made with a password (or a browser session) need a **crumb**, a token that proves the request comes from a page Jenkins served. Since Jenkins 2.176.2 the crumb is bound to the **web session**, so the session cookie that came with it must be sent too:

```sh
JAR=$(mktemp)
CRUMB=$(curl -s -u $AUTH -c "$JAR" http://localhost:8080/crumbIssuer/api/json \
  | sed -n 's/.*"crumb":"\([^"]*\)".*/\1/p')
curl -s -u $AUTH -b "$JAR" -H "Jenkins-Crumb: $CRUMB" -X POST http://localhost:8080/job/release/build
```

Without the cookie: `HTTP ERROR 403 No valid crumb was included in the request` ([Lab 02](../labs/02-no-valid-crumb/)). Do not turn CSRF protection off to make that go away.

### Common calls

| Call | Method |
| --- | --- |
| `/job/<job>/build` | POST: start a build |
| `/job/<job>/buildWithParameters?NAME=value` | POST: start a parameterized build |
| `/job/<job>/lastBuild/api/json` | GET: result of the latest build |
| `/job/<job>/<n>/stop` | POST: abort a build |
| `/job/<job>/config.xml` | GET: job definition; POST: replace it |
| `/queue/api/json` | GET: what is waiting and why |
| `/computer/api/json` | GET: nodes, online or not, executors |
| `/whoAmI/api/json` | GET: who Jenkins thinks you are |

## jenkins-cli.jar

A command-line client downloaded from your own server:

```sh
curl -sO http://localhost:8080/jnlpJars/jenkins-cli.jar
java -jar jenkins-cli.jar -s http://localhost:8080/ -auth admin:<api-token> help
java -jar jenkins-cli.jar -s http://localhost:8080/ -auth admin:<api-token> build hello-pipeline -f -v
java -jar jenkins-cli.jar -s http://localhost:8080/ -auth admin:<api-token> safe-restart
```

It needs Java on the machine where you run it. For most tasks `curl` and the REST API are simpler.

## Script console

**Manage Jenkins** > **Script Console** (`/script`) runs any Groovy code inside the controller, with full rights:

```groovy
Jenkins.instance.getAllItems(Job).each { println it.fullName }
```

Powerful for one-off repairs and inspection. It is also **remote code execution as a feature**: anyone with `Overall/Administer` can read every secret and run commands on the controller. Keep the number of administrators small, and prefer API calls or JCasC for anything repeatable.

## Backups

What to back up from `JENKINS_HOME`:

| Back up | Skip |
| --- | --- |
| `*.xml` (global config, `credentials.xml`) | `workspace/` (rebuilt by the next build) |
| `secrets/` (**with** the credentials; one without the other is useless) | `war/` (unpacked from the image) |
| `jobs/*/config.xml` and `jobs/*/builds/` (history) | `caches/`, `.cache/`, `logs/` if large |
| `users/`, `nodes/` | `plugins/` if your image installs them from `plugins.txt` |

With Configuration as Code, the YAML and Job DSL in Git already rebuild the configuration; the backup then mostly protects build history and any credentials that are not in JCasC.

A named volume, archived with a throwaway container:

```sh
docker compose stop jenkins       # or /quietDown and wait, for a consistent copy
docker run --rm \
  -v learn-jenkins-02_jenkins_home:/var/jenkins_home:ro \
  -v "$PWD":/backup \
  alpine tar czf /backup/jenkins_home-$(date +%F).tgz \
  --exclude=workspace --exclude=war -C /var/jenkins_home .
docker compose start jenkins
```

The volume name is `<compose project>_jenkins_home`; `docker volume ls` shows it. Restore is the reverse: extract into an empty volume, then start Jenkins. **Test the restore** on a second instance.

The `secrets/` directory and the backup file are as sensitive as every credential stored in Jenkins: encrypt the backup and limit who can read it.

## Upgrades

1. **Back up** `JENKINS_HOME`.
2. Read the [LTS upgrade guide](https://www.jenkins.io/doc/upgrade-guide/) for every LTS line you cross. It lists breaking changes and required Java versions.
3. Change the image tag (for example `2.x.y-lts-jdk21`), `docker compose build --pull`, `docker compose up -d`.
4. Update plugins: re-run the image build (unpinned plugins move to the latest compatible version) or use **Manage Jenkins** > **Plugins** > **Updates**.
5. Check **Manage Jenkins** for warnings (security advisories, deprecated plugins, old data) and the system log.

Upgrade often, in small steps. Security advisories for core and plugins are published at <https://www.jenkins.io/security/advisories/>, and Jenkins shows the ones that affect you on the Manage page.

## Plugin hygiene

- Install only what you use; remove plugins nobody needs.
- Pin versions in `plugins.txt` in production so a rebuild does not change behaviour; update deliberately.
- Watch for **deprecated** and **unmaintained** plugins (shown on the plugin page and in **Manage Jenkins**).
- After an update, `Failed to load: ...` in the log means a dependency is missing or too old ([Troubleshooting](05-troubleshooting.md)).

## Disk usage and build discarders

Every build keeps its log, test results and artifacts until it is deleted. Without limits `JENKINS_HOME` fills the disk.

```groovy
options { buildDiscarder(logRotator(numToKeepStr: '20', artifactNumToKeepStr: '5')) }
```

Also: archive only what you need, clean workspaces (`cleanWs()`), and check sizes with:

```sh
docker compose exec jenkins du -sh /var/jenkins_home/jobs/* /var/jenkins_home/workspace/* | sort -h | tail
```

## Security basics

- **0 executors on the built-in node**; run builds on agents ([usecase 06](../usecases/06-ssh-agents/)).
- Keep CSRF protection on; give scripts API tokens.
- Use an authorization strategy with roles (Matrix Authorization or Role-based Strategy plugins) once more than one person logs in. `loggedInUsersCanDoAnything`, used in this repo, is for a single admin.
- Do not expose Jenkins to the internet without a reverse proxy, TLS and a real login (SSO). The [nginx](../../nginx/), [Caddy](../../caddy/) and [Traefik](../../traefik/) sections show the proxy part.
- Do not mount `/var/run/docker.sock` into the controller: that is root on the host ([usecase 07](../usecases/07-docker-agents/)).

## Monitoring

- **Manage Jenkins** > **System Information** and **Load Statistics** (queue length vs executors over time).
- `/computer/api/json` and `/queue/api/json` for simple scripted checks: offline agents, long queues.
- The **Metrics** plugin adds health checks and JVM metrics; the **Prometheus metrics** plugin exposes them at `/prometheus/` for Prometheus to scrape.
- Watch JVM heap, disk usage of `JENKINS_HOME`, queue wait time and the number of offline agents.
