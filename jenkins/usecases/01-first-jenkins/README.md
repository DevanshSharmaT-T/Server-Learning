# 01 — Your First Jenkins

**Level:** 🟢 Beginner · **Time:** ~25 min

## Goal

Run the official Jenkins image, unlock it, go through the setup wizard, and run a first freestyle job. See what Jenkins stores in its volume and why that volume matters.

## Diagram

```
 browser ──── localhost:8080 ────>┌─ container jenkins ───────────────┐
                                  │ Jenkins controller                │
                                  │ built-in node, 2 executors        │
                                  │ /var/jenkins_home ── volume ──────┼──> jenkins_home
                                  └───────────────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | One `jenkins/jenkins:lts-jdk21` service, port 8080, named volume `jenkins_home` |
| `verify.sh` | Checks that Jenkins answers, that `JENKINS_HOME` is a named volume, and that port 50000 is not published |

## Run

```sh
docker compose up -d
docker compose logs -f jenkins
```

Wait for these lines (30-90 s), then press `Ctrl+C`:

```
Jenkins initial setup is required. An admin user has been created and a password generated.
Please use the following password to proceed to installation:

3f2c...a91b

This may also be found at: /var/jenkins_home/secrets/initialAdminPassword
...
Jenkins is fully up and running
```

## Walkthrough

### 1. Unlock

Open http://localhost:8080. The **Unlock Jenkins** page asks for the initial admin password. Get it without scrolling through logs:

```sh
docker compose exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword
```

This one-time password proves you have access to the server's files. Anyone who reaches port 8080 before you do and has that password owns the server, which is why a fresh Jenkins should never be exposed to the internet.

### 2. Plugins

Choose **Install suggested plugins**. Jenkins downloads about 20 plugins (Git, Pipeline, Credentials, Timestamper, a few UI plugins) and their dependencies. This takes a few minutes and needs internet access from the container.

Core Jenkins alone can barely do anything. Pipelines, Git support and even the folder view are plugins.

### 3. First admin user

Fill in **Create First Admin User**: user name, password, full name, email. Then **Save and Continue**. The **Instance Configuration** page proposes `http://localhost:8080/` as the Jenkins URL; keep it and click **Save and Finish**, then **Start using Jenkins**.

`initialAdminPassword` is deleted now. From here on you log in with the user you created.

### 4. A freestyle job

1. **New Item** > name `hello` > **Freestyle project** > **OK**.
2. **Build Steps** > **Add build step** > **Execute shell**:

   ```sh
   echo "hello from $JOB_NAME build $BUILD_NUMBER on $NODE_NAME"
   uname -a
   ```

3. **Save**, then **Build Now** in the left menu.
4. Click build **#1** in **Build History** > **Console Output**:

   ```
   Started by user admin
   Running as SYSTEM
   Building in workspace /var/jenkins_home/workspace/hello
   [hello] $ /bin/sh -xe /tmp/jenkins123.sh
   + echo hello from hello build 1 on built-in
   hello from hello build 1 on built-in
   ...
   Finished: SUCCESS
   ```

Notes:

- `JOB_NAME`, `BUILD_NUMBER`, `NODE_NAME` are environment variables Jenkins sets for every build. The full list is at http://localhost:8080/env-vars.html.
- `built-in` is the controller itself. Here builds run on the controller; [usecase 06](../06-ssh-agents/) moves them to an agent, as production setups should.
- `/bin/sh -xe`: Jenkins runs the script with `-x` (print each command with `+`) and `-e` (stop at the first failing command). A non-zero exit code makes the build `FAILURE`.

Run it a few more times. Each run is a numbered build with its own log.

### 5. What landed in the volume

```sh
docker compose exec jenkins ls /var/jenkins_home
docker compose exec jenkins ls /var/jenkins_home/jobs/hello
docker compose exec jenkins cat /var/jenkins_home/jobs/hello/config.xml
```

```
config.xml  jobs  plugins  secrets  users  workspace  war  ...
```

| Path | Contents |
| --- | --- |
| `config.xml` | Global settings (security, executors, views) |
| `jobs/hello/config.xml` | Your job, as XML: everything you clicked |
| `jobs/hello/builds/1/log` | Console output of build #1 |
| `plugins/` | The plugins the wizard installed |
| `users/` | Your admin user (password stored as a hash) |
| `secrets/` | Keys that encrypt credentials. Protect this |
| `workspace/hello/` | The job's working directory on the controller |

Everything Jenkins knows is in this directory. That is why it is a **named volume**: the container can be deleted and recreated, the volume stays.

## Verify

```sh
./verify.sh
```

It works before or after you finish the wizard: it checks the `X-Jenkins` header on `/login`, that `config.xml` exists, that `/var/jenkins_home` is a named volume mount, and that only port 8080 is published.

## Gotchas

- **Two passwords.** `initialAdminPassword` is only for the unlock page. After the wizard, use the admin user you created.
- **Plugin download fails** in the wizard: the container has no internet access (proxy, DNS). **Retry** works once the network does. Usecase 02 installs plugins at image build time instead.
- **A bind mount instead of a volume** (`./jenkins_home:/var/jenkins_home`) fails with `Can not write to /var/jenkins_home/copy_reference_file.log. Wrong volume permissions?` unless the directory belongs to uid 1000.
- **The UI is the only copy.** Everything here was configured by clicking. Nothing is in Git, and rebuilding the server means clicking again. Usecase 02 fixes that.
- **Port 50000** appears in many tutorials. It is for inbound agents only; do not publish it unless you use them.

## Try next

- `docker compose down` then `docker compose up -d`: log in with your user, and the `hello` job and its builds are still there. The container was new; the volume was not.
- `docker compose down -v` then `docker compose up -d`: the volume is deleted. Jenkins asks for a new unlock password and everything is gone.
- **Manage Jenkins** > **Nodes** > **Built-In Node**: see its 2 executors. Start several builds of `hello` with a `sleep 20` in the script and watch the third one wait in the queue.
- Open http://localhost:8080/api/json?pretty=true while logged in: the same data as the dashboard, as JSON. Usecase 02 uses it in scripts.

## Clean up

```sh
docker compose down -v
```
