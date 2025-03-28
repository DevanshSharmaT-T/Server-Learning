# Troubleshooting

First steps, always:

```sh
docker compose ps                                   # running? healthy?
docker compose logs --tail 100 jenkins              # startup, plugins, JCasC, agents
curl -sI http://localhost:8080/login | head -5      # does Jenkins answer, which version?
```

Then, for a failed build, the **console log** (`/job/<job>/<n>/console`): read it from the **first** error, not the last line. For a build that never starts, hover over it in the **Build Queue** panel: the tooltip says why it waits.

Error texts below are quoted from current LTS releases; the exact wording can vary between versions and plugins, so search for the distinctive part.

---

## Jenkins does not start: `Can not write to /var/jenkins_home/copy_reference_file.log. Wrong volume permissions?`

**Cause:** `/var/jenkins_home` is a **bind mount** of a host directory that the container user (uid 1000) cannot write. Often the directory was created by Docker or by root.

**Fix:** Use a named volume (`jenkins_home:/var/jenkins_home`), or give the directory to uid 1000:

```sh
sudo chown -R 1000:1000 ./jenkins_home
```

Do not run the container as root to work around it.

---

## Jenkins does not start: `io.jenkins.plugins.casc.ConfiguratorException`

**Cause:** Configuration as Code could not apply `jenkins.yaml`, and Jenkins stops starting. The message names the problem, for example:

- `Invalid configuration elements for type: class hudson.model.Hudson : systemMesage.` or `No configurator for the following root elements: ...`: a typo or a key from a plugin that is not installed.
- A YAML error with a line and column: wrong indentation, a tab, a missing `:`.
- `UnknownAttributesException` / `Available attributes : ...`: a key in the wrong place; the list shows the valid ones.

**Fix:** Correct the key (compare with **View Configuration** on a working server, or the JCasC **Documentation** page), then `docker compose restart jenkins`. Practice: [Lab 01](../labs/01-casc-wont-load/).

```sh
docker compose logs jenkins | grep -iE 'casc|configurator' | head
```

---

## Nobody can log in after a config change: `Found unresolved variable ... Will default to empty string`

**Cause:** `jenkins.yaml` uses `${SOME_VAR}` but that variable is not set in the container (a typo, or a different name in `docker-compose.yml`). JCasC substitutes an **empty string** and only logs a line. For a password, the admin user now has an empty password, or a different one than you expect.

**Fix:** Make the names match, check with `docker compose exec jenkins printenv | grep -i pass`, restart. Use `${VAR:?}`-style checks in Compose (`${JENKINS_ADMIN_PASSWORD:?set it}`) to fail early when a variable is missing on the host. Practice: [Lab 01](../labs/01-casc-wont-load/).

---

## Plugins: `Failed to load: <plugin name> (<version>)`

**Cause:** A plugin needs another plugin that is missing or too old, or a newer Jenkins core than the one installed. The lines after it say which, e.g. `Plugin is missing: ...` or `Update required: ...`. Common after updating one plugin alone, or after pinning core but not plugins.

**Fix:** Install all plugins with `jenkins-plugin-cli` in the image, which resolves dependencies at build time and fails the build instead of the server. Pin versions that are known to work together. Rebuild: `docker compose build --pull && docker compose up -d`.

---

## `HTTP ERROR 403 No valid crumb was included in the request`

**Cause:** A `POST` authenticated with a password or browser session came without a valid CSRF crumb, or with a crumb from a **different web session** (crumbs are bound to the session cookie). Typical in scripts that fetch a crumb with one `curl` and post with another without keeping cookies.

**Fix:** Keep the cookie (`curl -c jar` for the crumb, `curl -b jar` for the POST), or better, authenticate with an **API token**, which needs no crumb. Never disable CSRF protection. Practice: [Lab 02](../labs/02-no-valid-crumb/).

---

## `org.jenkinsci.plugins.scriptsecurity.sandbox.RejectedAccessException: Scripts not permitted to use new java.io.File java.lang.String`

**Cause:** A sandboxed pipeline called a Groovy/Java method that is not on the sandbox whitelist. `new File(...)` is the classic one. It would also read the **controller's** disk, not the workspace.

**Fix:** Use a pipeline step: `readFile`, `writeFile`, `fileExists`, `readJSON` (Pipeline Utility Steps), `sh`. Approving the signature under **In-process Script Approval** allows it for every pipeline on the server; avoid that unless you understand the method. Practice: [Lab 03](../labs/03-script-not-permitted/).

---

## Build waits forever: `Still waiting to schedule task` / `There are no nodes with the label ‘docker’`

**Cause:** No online node matches the pipeline's `agent { label '...' }`. Variants:

| Queue reason | Meaning |
| --- | --- |
| `There are no nodes with the label ‘X’` | No node has that label at all (typo, wrong label) |
| `‘agent-1’ is offline` / `All nodes of label ‘X’ are offline` | The node exists but is not connected |
| `Waiting for next available executor on ‘X’` | Nodes exist, all executors are busy |
| `Waiting for next available executor` with only the built-in node | The built-in node has 0 executors and there is no agent |

**Fix:** Compare the label in the Jenkinsfile with the node's labels (`/computer/<node>/`). For offline nodes read `/computer/<node>/log`. Cancel the stuck item with the **x** in the Build Queue panel. Add a `timeout` to `options` so builds do not wait for ever. Practice: [Lab 04](../labs/04-waiting-for-executor/).

---

## SSH agent offline: `java.net.UnknownHostException: agent`

**Cause:** The node's `host` does not resolve from the controller. In Compose, use the **service name** (or `hostname:`) of the agent container, on the same network.

**Fix:** Correct `host:` in the node config (or `jenkins.yaml`), reload, then **Launch agent** on the node page. Check from the controller: `docker compose exec jenkins getent hosts agent-1`.

Other SSH agent failures in `/computer/<node>/log`:

| Message (abridged) | Cause |
| --- | --- |
| `Connection refused` | sshd not running on the agent, wrong port |
| `Authentication failed` / `Server rejected the 1 private key(s)` | Public key not in the agent's `authorized_keys`, wrong user, wrong credential |
| `Host key verification failed` / `No entry currently exists in the Known Hosts file for this host` | Strict host key strategy and the key is unknown or changed. Add it to `known_hosts` or trust it on the node page |
| `java: not found` / `Java version ... is too old` | No suitable Java on the agent; set `javaPath` or install it |

Practice: [Lab 04](../labs/04-waiting-for-executor/), [usecase 06](../usecases/06-ssh-agents/).

---

## `Cannot connect to the Docker daemon at tcp://docker:2375. Is the docker daemon running?`

**Cause:** The Docker CLI inside Jenkins (or an agent) cannot reach a daemon at `DOCKER_HOST`. With `docker:dind` and `DOCKER_TLS_CERTDIR` set, the daemon listens with **TLS on 2376**, not on 2375. Other causes: the `docker` service is not running or not healthy yet, a wrong host name.

Fixing only the port often leads to the next error: `Client sent an HTTP request to an HTTPS server.` (TLS not configured on the client) or a certificate error (client certificates not mounted).

**Fix:** The client needs all three: `DOCKER_HOST=tcp://docker:2376`, `DOCKER_TLS_VERIFY=1`, `DOCKER_CERT_PATH=/certs/client` with the certificates volume mounted. Test with `docker compose exec jenkins docker version`. Practice: [Lab 05](../labs/05-cannot-connect-to-docker/).

## `docker: not found`

**Cause:** A pipeline uses `agent { docker { ... } }` or `sh 'docker ...'` on a node without the Docker CLI. The official Jenkins image has no Docker CLI.

**Fix:** Install the CLI in your Jenkins (or agent) image, as [usecase 07](../usecases/07-docker-agents/) does with `COPY --from=docker:29-cli ...`. The daemon is a separate service.

---

## `ERROR: Couldn't find any revision to build. Verify the repository and branch configuration for this job.`

**Cause:** The Git checkout worked, but the branch spec matches nothing. Classic: the job asks for `*/master` while the repository uses `main` (or the other way round), or the repository is empty.

**Fix:** Check the branches on the server (`git ls-remote <url>`) and set the branch spec (`branch('*/main')` in Job DSL, **Branches to build** in the UI). See [usecase 05](../usecases/05-pipeline-from-git/).

---

## `Warning: A secret was passed to "sh" using Groovy String interpolation, which is insecure.`

**Cause:** A credential variable was inserted into a **double-quoted** Groovy string (`sh "curl -u ${TOKEN} ..."`), so Groovy put the secret into the command text.

**Fix:** Use single quotes and let the shell expand it: `sh 'curl -u "$TOKEN" ...'`. See [usecase 04](../usecases/04-credentials/).

A related surprise: a secret that is **not masked** (`****`) in the log usually differs from what is printed, for example a trailing newline in the secret file, or the value was transformed (base64, URL-encoded) before printing.

---

## `java.lang.OutOfMemoryError: Java heap space`

**Cause:** The controller JVM ran out of heap: big builds logs parsed in memory, many concurrent pipelines, huge test reports, a plugin leak, or simply too small a heap for the container.

**Fix:** Raise the heap (`JENKINS_JAVA_OPTS=-Xmx2g`) and the container's memory limit together; the heap must fit inside the limit with room to spare. Move work off the controller. Limit history with build discarders. If it keeps happening, take a heap dump and look for the plugin responsible.

---

## Build hangs at `input`

**Cause:** The pipeline reached an `input` step ("Proceed or Abort?") and waits for a person. While it waits it holds an **executor** if the `input` is inside a stage with an agent.

**Fix:** Click **Proceed** / **Abort** in the console or Stage View. In the Jenkinsfile, put `input` in a stage with `agent none` and wrap it in `timeout(time: 1, unit: 'HOURS')` so it does not block an executor for ever.

---

## UI is slow, builds pile up

- **Load Statistics** (`/load-statistics`): queue length above executors for long periods means too few agents.
- `/manage/systemInfo` and the system log for GC or memory warnings.
- Big build histories and `depth=` API calls from external tools are common causes; use build discarders and `tree=`.
