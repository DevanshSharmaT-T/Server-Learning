# 04 — Credentials

**Level:** 🟡 Intermediate · **Time:** ~30 min

## Goal

Store secrets in Jenkins' credentials store, create them from Configuration as Code without writing them into the YAML, and use them in a pipeline with `withCredentials` and `credentials()` so they are masked in the log and never pass through Groovy.

## Diagram

```
 ./secrets/deploy_token.txt ── Compose secret ──> /run/secrets/deploy_token ─┐
 REGISTRY_PASSWORD (env) ─────────────────────────────────────────────────┐ │
                                                                          v v
 ┌─ jenkins ─────────────────────────────────────────────────────────────────────┐
 │ casc/jenkins.yaml ── credentials store (encrypted in JENKINS_HOME)            │
 │                        deploy-token     secret text                          │
 │                        registry-login   ci-bot / password                    │
 │                                │ by ID                                       │
 │ credentials-demo ──────────────┘                                             │
 │   withCredentials(... 'deploy-token' ...)  >  $TOKEN in sh, **** in the log   │
 │   credentials('registry-login')            >  $REGISTRY_USR / $REGISTRY_PSW   │
 └───────────────────────────────────────────────────────────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `secrets/deploy_token.txt` | A fake token, passed as a Compose secret. Written without a trailing newline |
| `casc/jenkins.yaml` | Base config plus a `credentials:` section with two credentials |
| `casc/jobs.groovy` | Creates the pipeline job `credentials-demo` |
| `pipelines/credentials-demo.Jenkinsfile` | Uses both credentials |
| `docker-compose.yml` | Adds the `deploy_token` secret and the `REGISTRY_PASSWORD` variable |
| `Dockerfile`, `plugins.txt` | Same as usecase 02. `credentials-binding` provides `withCredentials` |
| `verify.sh` | Runs the pipeline and checks that the secrets are masked and never printed |

## Run

```sh
docker compose up -d --build
```

Log in as `admin` / `admin`. **Manage Jenkins** > **Credentials** shows `deploy-token` and `registry-login` in the global domain of the system store. Their values are not visible in the UI. Run `credentials-demo`.

## Walkthrough

### Credentials from JCasC

```yaml
credentials:
  system:
    domainCredentials:
      - credentials:
          - string:
              scope: GLOBAL
              id: deploy-token
              secret: ${readFile:/run/secrets/deploy_token}
          - usernamePassword:
              scope: GLOBAL
              id: registry-login
              username: ci-bot
              usernameSecret: false
              password: ${REGISTRY_PASSWORD}
```

- The **ID** is how jobs refer to a credential. Pick stable, readable IDs; the value can change without touching any Jenkinsfile.
- `scope: GLOBAL` lets jobs use it. `SYSTEM` would restrict it to Jenkins itself (agent connections, [usecase 06](../06-ssh-agents/)).
- `${readFile:...}` reads the secret from a file at configuration time. Compose mounts `secrets:` at `/run/secrets/<name>`, outside the image and outside the YAML.
- `${REGISTRY_PASSWORD}` comes from the environment. Simpler, but environment variables are visible in `docker inspect`; files are the better choice.
- Jenkins stores both values encrypted in `JENKINS_HOME/credentials.xml`, with keys in `JENKINS_HOME/secrets/`.

### `withCredentials`

```groovy
withCredentials([string(credentialsId: 'deploy-token', variable: 'TOKEN')]) {
  sh 'echo "token is $TOKEN"'
}
```

Inside the block, `TOKEN` is an environment variable of the `sh` steps. Jenkins also watches the console output and replaces the value with `****`:

```
+ echo token is ****
token is ****
```

Other bindings: `usernamePassword(credentialsId: ..., usernameVariable: 'U', passwordVariable: 'P')`, `file(credentialsId: ..., variable: 'KUBECONFIG')`, `sshUserPrivateKey(...)`. The **Snippet Generator** (**Pipeline Syntax** link on the job page) writes them for you.

### `credentials()` in `environment`

```groovy
environment {
  REGISTRY = credentials('registry-login')
}
```

For a username/password credential this sets three variables for the whole pipeline: `REGISTRY` (`user:password`), `REGISTRY_USR` and `REGISTRY_PSW`. The password parts are masked. For a secret text credential it sets only `REGISTRY`.

### Single quotes, always

The pipeline uses `sh '...'` (single quotes): the shell expands `$TOKEN` at run time. **Do not** do this:

```groovy
sh "echo token is ${TOKEN}"     // double quotes: Groovy inserts the value into the command
```

Groovy builds the command string with the secret inside it before the shell runs. The value can then end up in places masking does not cover (process listings on the agent, exceptions, other plugins), and Jenkins prints:

```
Warning: A secret was passed to "sh" using Groovy String interpolation, which is insecure.
		 Affected argument(s) used the following variable(s): [TOKEN]
		 See https://jenkins.io/redirect/groovy-string-interpolation for details.
```

### Masking is a safety net, not a wall

Masking replaces the exact value in the log. Anyone who can change the Jenkinsfile can still leak a secret: `echo $TOKEN | base64`, or writing it to an archived file. Protect who can edit pipelines and which credentials each job can use (folder-scoped credentials, authorization).

## Verify

```sh
./verify.sh
```

It checks that both credential IDs exist, runs the pipeline, and checks that the console contains `token is ****` and `ci-bot`, and does **not** contain the token or the registry password.

## Gotchas

- **Trailing newline.** `echo token > file` writes `token\n`, and the credential then holds the newline too. Tools that send it (HTTP headers, `docker login`) may reject it, and log masking can miss the value when it is printed without that newline. Write secret files with `printf '%s' "$value" > file`, as `secrets/deploy_token.txt` is.
- **Usernames may or may not be masked.** A username/password credential has a "Treat username as secret" option (`usernameSecret` in JCasC). Here it is `false`, so `ci-bot` is printed.
- **Short or common values** can mask unrelated text: a password `admin` turns every `admin` in the log into `****`.
- **`set -x` and masking:** Jenkins' `sh` runs with `-x`, so commands are printed with variables expanded. Masking covers them; your own scripts that print secrets in transformed form are not covered.
- **Real secrets never go in Git.** `secrets/deploy_token.txt` is fake and committed only so the usecase runs. In a real project, git-ignore that directory or use a secrets manager plugin (HashiCorp Vault, AWS Secrets Manager, ...).

## Try next

- Change the first stage to `sh "echo token is ${TOKEN}"` (double quotes), reload the configuration, build, and find the warning in the console.
- Add a `file` credential: a Compose secret with some JSON, a `file:` entry in `jenkins.yaml` (`fileName`, `secretBytes: ${readFileBase64:/run/secrets/...}`), and `withCredentials([file(credentialsId: '...', variable: 'CFG')]) { sh 'wc -c "$CFG"' }`.
- Print the token transformed, `sh 'echo "$TOKEN" | rev'`: masking only knows the exact value, so the reversed token appears in the log. That is why access to Jenkinsfiles matters.

## Clean up

```sh
docker compose down -v
```
