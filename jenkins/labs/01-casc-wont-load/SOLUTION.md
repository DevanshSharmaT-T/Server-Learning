# Solution — Lab 01

## Root cause

Two bugs in `casc/jenkins.yaml`, found one after the other.

### 1. An unknown key stops the startup

```yaml
jenkins:
  systemMesage: "Lab 01: Jenkins is configured"
```

Configuration as Code validates every key against the configuration model of Jenkins and its plugins. `systemMesage` does not exist, so JCasC throws and Jenkins does not finish starting. The log shows something like (wording varies by version):

```
io.jenkins.plugins.casc.ConfiguratorException: Invalid configuration elements for type: class hudson.model.Hudson : systemMesage.
Available attributes : ... systemMessage ...
```

JCasC is strict on purpose: a silently ignored typo in a security setting would be worse than a server that refuses to start.

### 2. A missing variable becomes an empty string

```yaml
          password: ${ADMIN_PASSWORD}
```

`docker-compose.yml` sets `JENKINS_ADMIN_PASSWORD`, not `ADMIN_PASSWORD`. JCasC does **not** fail on an unset variable. It logs:

```
Found unresolved variable ADMIN_PASSWORD. Will default to empty string
```

and the `admin` user gets an **empty password**. Jenkins starts, `admin` / `admin` is rejected, and nothing on screen explains why.

## Fix

```diff
 jenkins:
-  systemMesage: "Lab 01: Jenkins is configured"
+  systemMessage: "Lab 01: Jenkins is configured"
   ...
       users:
         - id: admin
-          password: ${ADMIN_PASSWORD}
+          password: ${JENKINS_ADMIN_PASSWORD}
```

```sh
docker compose restart jenkins
./verify.sh
```

## Lesson

- **Read the logs first.** `ConfiguratorException` names the bad key and lists the valid ones. Most JCasC problems are solved by that one line.
- **Typos fail loudly, missing variables fail silently.** Guard secrets where they enter: in Compose, `${JENKINS_ADMIN_PASSWORD:?must be set}` stops `docker compose up` when the variable is missing on the host. In JCasC, `${VAR:-default}` makes a default explicit.
- **Validate before deploying.** Export a working configuration (**Manage Jenkins** > **Configuration as Code** > **View Configuration**) to compare keys, and test YAML changes on a throwaway instance (`docker compose up` with the new file) before they reach the real server.
- Do not "fix" the login by hardcoding the password in the YAML: that file goes into Git.
