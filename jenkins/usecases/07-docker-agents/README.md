# 07 — Docker Agents

**Level:** 🔴 Advanced · **Time:** ~40 min

## Goal

Run each pipeline stage in a throwaway container with exactly the tools it needs: Python for one stage, Node.js for another, nothing installed on any agent. Jenkins drives a separate Docker daemon over TLS, without mounting the host's Docker socket.

## Diagram

```
 ┌─ jenkins ─────────────────────────────┐   TLS :2376    ┌─ docker (docker:29-dind) ─────────────┐
 │ docker CLI + plugin docker-workflow   │ ─────────────> │ dockerd, privileged                   │
 │ DOCKER_HOST=tcp://docker:2376         │  client certs  │  ├─ python:3.13-alpine  (stage Python)│
 │ /certs/client (ro) <──────────────────┼── docker-certs─┤  └─ node:22-alpine     (stage Node)  │
 │ /var/jenkins_home <───────────────────┼── jenkins_home ┼─> /var/jenkins_home (same path)       │
 └───────────────────────────────────────┘                └───────────────────────────────────────┘
          ^ only 8080 published                                  nothing published
```

## Files

| File | Purpose |
| --- | --- |
| `Dockerfile` | The usual image plus the Docker CLI (copied from `docker:29-cli`) and the `docker-workflow` plugin |
| `plugins.txt` | Same as usecase 02 |
| `docker-compose.yml` | `docker` (dind with TLS) and `jenkins` with the client settings |
| `casc/jenkins.yaml`, `casc/jobs.groovy` | Base config; creates the pipeline job `polyglot` |
| `pipelines/polyglot.Jenkinsfile` | Python stage, Node stage, a stage comparing their workspaces |
| `verify.sh` | Runs the pipeline; checks versions, no `docker.sock`, no privileged Jenkins |

## Run

```sh
docker compose up -d --build
```

Needs more memory than the other usecases: Jenkins, a Docker daemon, and the build containers. The first build pulls `python:3.13-alpine` and `node:22-alpine` **inside** the dind container, which takes a while; later builds reuse them until you run `down -v`.

Log in as `admin` / `admin`, run `polyglot`.

## Walkthrough

### The image

```Dockerfile
COPY --from=docker:29-cli /usr/local/bin/docker /usr/local/bin/docker
RUN jenkins-plugin-cli --plugins docker-workflow
```

Jenkins needs only the Docker **CLI**: a single static binary, copied from the official `docker:29-cli` image. The **daemon** runs in the separate `docker` service. The `docker-workflow` plugin ("Docker Pipeline") adds `agent { docker { ... } }` and the `docker.image(...).inside { }` steps.

The first lines of this `Dockerfile` are identical to the other usecases, so Docker reuses the cached plugin layer and only adds the two new layers.

### Connecting to the daemon over TLS

The `docker:dind` image, with `DOCKER_TLS_CERTDIR=/certs`, generates a certificate authority, a server certificate and a client certificate at startup, and listens on **2376 with TLS**. The client certificates land in `/certs/client`, a volume that Jenkins mounts read-only.

Jenkins' Docker CLI reads three variables:

| Variable | Value | Meaning |
| --- | --- | --- |
| `DOCKER_HOST` | `tcp://docker:2376` | Where the daemon is |
| `DOCKER_TLS_VERIFY` | `1` | Use TLS and verify the server's certificate |
| `DOCKER_CERT_PATH` | `/certs/client` | Where `ca.pem`, `cert.pem`, `key.pem` are |

Check by hand:

```sh
docker compose exec jenkins docker version       # Client and Server sections
docker compose exec jenkins docker ps            # containers running inside dind
```

This is the setup from the official Jenkins Docker installation guide.

### Why `jenkins_home` is mounted into dind too

For `agent { docker { ... } }`, Jenkins runs roughly:

```sh
docker run -t -d -u 1000:1000 -w /var/jenkins_home/workspace/polyglot \
  -v /var/jenkins_home/workspace/polyglot:/var/jenkins_home/workspace/polyglot:rw,z \
  python:3.13-alpine cat
```

then `docker exec`s each `sh` step into that container. The `-v` path is resolved by the **daemon**, inside the dind container, not by Jenkins. Because dind mounts the same volume at the same path, the build container sees the same workspace as Jenkins. Without it, the stage would run in an empty directory.

### The pipeline

```groovy
pipeline {
  agent none
  stages {
    stage('Python') {
      agent { docker { image 'python:3.13-alpine' } }
      steps { sh 'python --version' }
    }
    stage('Node') {
      agent { docker { image 'node:22-alpine' } }
      steps { sh 'node --version' }
    }
  }
}
```

- `agent none` at the top: every stage picks its own agent.
- Each `docker` agent starts a fresh container from the image, runs the steps, and removes the container at the end of the stage. Nothing is left behind except the workspace.
- The container runs as uid 1000 (the Jenkins user), so files it writes in the workspace belong to Jenkins.
- Images are not installed on any agent; a stage that needs Go just names `golang:1.24-alpine`.
- `stash` / `unstash` move the small text files to the last stage, which shows the workspace path each container saw.

Here the container is started from the controller, because it is the only node and has the Docker CLI. Production setups put the Docker CLI and daemon access on **agents**, with 0 executors on the controller as in usecase 06; the pipeline stays the same with `agent { docker { image '...'; label 'docker' } }`.

### Why not just mount `/var/run/docker.sock`?

Many tutorials do `-v /var/run/docker.sock:/var/run/docker.sock`. Any process that can talk to that socket can start a container with `--privileged -v /:/host` and own the **host**. Every Jenkinsfile author would effectively be root on your server.

The dind service here is `privileged: true`, which is also root-equivalent on the host, but it is isolated in its own container, not exposed to builds directly, and it can be replaced by better options:

| Option | Notes |
| --- | --- |
| Docker on dedicated agents (VMs) | Builds can only harm the agent VM. Common and simple |
| Rootless Docker / Podman on agents | Daemon without root privileges |
| Kubernetes agents (plugin `kubernetes`) | A pod per build, with per-stage containers |
| Kaniko, BuildKit (rootless) | Build images without a privileged daemon |

## Verify

```sh
./verify.sh
```

Allows up to 10 minutes for the first build (image pulls). Checks: `SUCCESS`, `Python 3.13` and `v22.` in the console, no `docker.sock` mount on `jenkins`, `jenkins` not privileged, `docker` not published.

## Gotchas

- **`docker: not found`**: the image has no Docker CLI. The `COPY --from=docker:29-cli` line installs it.
- **`Cannot connect to the Docker daemon at tcp://docker:2375`**: wrong port; with TLS it is 2376 ([Lab 05](../../labs/05-cannot-connect-to-docker/)).
- **Empty workspace inside the container**: dind does not share `/var/jenkins_home` at the same path.
- **`Jenkins does not seem to be running inside a container`** is an informational line from `docker-workflow`, not an error.
- **Alpine images** use `sh` (BusyBox), not bash. `sh` steps work; bash-only scripts need a Debian-based image.
- **dind loses images** on `down -v` (its `/var/lib/docker` is an anonymous volume). Add a named volume for `/var/lib/docker` to keep a cache.

## Try next

- Add a Go stage: `agent { docker { image 'golang:1.24-alpine' } }` with `sh 'go version'`, reload, build.
- Use `args`: `agent { docker { image 'python:3.13-alpine'; args '-e PIP_NO_CACHE_DIR=1' } }`.
- Build an image in a pipeline with `sh 'docker build -t demo .'` in a stage that runs on the controller (it has the CLI and `DOCKER_HOST`). The image ends up inside dind.
- Run `docker compose exec docker docker ps` during a build to see the build containers appear and disappear.

## Clean up

```sh
docker compose down -v
```
