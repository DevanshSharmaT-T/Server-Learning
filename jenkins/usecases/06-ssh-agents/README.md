# 06 — SSH Agents

**Level:** 🔴 Advanced · **Time:** ~40 min

## Goal

Move every build off the controller onto an agent that Jenkins reaches over SSH. Set the controller's executors to 0, connect an agent with a key pair created at startup, and route builds to it with a label.

## Diagram

```
 keygen (one-shot) ── ssh-keygen ──> volume ssh-keys: id_ed25519, id_ed25519.pub
                                         │ ro                     │ ro
                                         v                        v
 ┌─ jenkins (controller) ─────────────────────┐        ┌─ agent-1 ──────────────────────┐
 │ executors: 0                               │  SSH   │ sshd :22                       │
 │ credential agent-ssh-key (private key) ────┼───────>│ authorized_keys <- .pub        │
 │ node agent-1, label linux                  │  :22   │ java + agent.jar (copied over) │
 │ job on-agent: agent { label 'linux' } ─────┼───────>│ workspace /home/jenkins/agent  │
 └────────────────────────────────────────────┘        └────────────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `docker-compose.yml` | `keygen` (one-shot), `agent-1` (`jenkins/ssh-agent:jdk21`), `jenkins` |
| `casc/jenkins.yaml` | `numExecutors: 0`, the SSH key credential, the node `agent-1` with its SSH launcher |
| `casc/jobs.groovy` | Creates the pipeline job `on-agent` |
| `pipelines/on-agent.Jenkinsfile` | `agent { label 'linux' }`; prints where it runs |
| `Dockerfile`, `plugins.txt` | Same as usecase 02. `ssh-slaves` is the SSH Build Agents plugin |
| `verify.sh` | Checks 0 executors on the controller, agent online, build on `agent-1` |

## Run

```sh
docker compose up -d --build
```

Log in as `admin` / `admin`. **Manage Jenkins** > **Nodes** lists **Built-In Node** (0 executors) and **agent-1**. The agent may show as offline for the first seconds while the controller connects. Run `on-agent`.

## Walkthrough

### Why not build on the controller

A build on the built-in node runs as the same user as Jenkins, in the same file system. Its `sh` steps can read `JENKINS_HOME`: `credentials.xml`, `secrets/master.key`, every job's config. Anyone who can change a Jenkinsfile can then read every secret. With **0 executors** on the controller, nothing can run there; builds wait for an agent instead.

### The key pair

`keygen` runs once and leaves two files in the `ssh-keys` volume:

| File | Used by |
| --- | --- |
| `id_ed25519` (private) | The controller, as the credential `agent-ssh-key` (`${readFile:/keys/id_ed25519}`) |
| `id_ed25519.pub` (public) | The agent: `setup-sshd` writes `JENKINS_AGENT_SSH_PUBKEY` into `/home/jenkins/.ssh/authorized_keys` |

The credential has `scope: SYSTEM`: Jenkins uses it to launch agents, but pipelines cannot bind it with `withCredentials`.

In production the key is generated once by a person or a secrets manager, and the agent is a VM with the public key installed by configuration management.

### The node

```yaml
nodes:
  - permanent:
      name: agent-1
      labelString: linux
      remoteFS: /home/jenkins/agent
      numExecutors: 2
      retentionStrategy: always
      launcher:
        SSHLauncher:
          host: agent-1
          port: 22
          credentialsId: agent-ssh-key
          javaPath: /opt/java/openjdk/bin/java
          sshHostKeyVerificationStrategy:
            manuallyTrustedKeyVerificationStrategy:
              requireInitialManualTrust: false
```

| Key | Meaning |
| --- | --- |
| `permanent` | A node that always exists (as opposed to cloud agents created per build) |
| `labelString` | Space-separated labels. Pipelines ask for labels, not for node names |
| `remoteFS` | Agent root directory: workspaces and `agent.jar` live here |
| `retentionStrategy: always` | Keep the agent connected all the time |
| `host` | Name the controller connects to: the Compose service / `hostname` |
| `javaPath` | Java on the agent. The `jenkins/ssh-agent` image has it at `/opt/java/openjdk` |

To start the agent, the controller connects over SSH, copies `agent.jar` into `remoteFS`, and runs it with that Java. The agent's log at **Nodes** > **agent-1** > **Log** shows each step and ends with `Agent successfully connected and online`.

### Host key verification

SSH protects against connecting to the wrong machine by checking the server's **host key**.

| Strategy | Behaviour | Use |
| --- | --- | --- |
| `manuallyTrustedKeyVerificationStrategy` with `requireInitialManualTrust: false` | Trust the key seen at first connection, then alert if it changes | This lab: containers get new host keys on recreate |
| `knownHostsFileKeyVerificationStrategy` | Check against `~/.ssh/known_hosts` on the controller | Production with stable VMs |
| `manuallyProvidedKeyVerificationStrategy` | The expected key is in the node config | Production, configuration as code |
| `nonVerifyingKeyVerificationStrategy` | No check at all | Never outside a lab |

### Labels route builds

```groovy
agent { label 'linux' }
```

Jenkins looks for an online node with the label `linux` and a free executor. With `agent-1` online, the console starts with:

```
Running on agent-1 in /home/jenkins/agent/workspace/on-agent
+ hostname
agent-1
+ whoami
jenkins
```

Labels can be combined: `label 'linux && amd64'`, `label 'docker || podman'`.

### SSH or inbound?

SSH needs the controller to reach the agent. When it cannot (agent behind NAT, on a laptop, in another network), use an **inbound** agent: the agent connects to the controller, over WebSocket on port 8080 or over TCP port 50000, with the `jenkins/inbound-agent` image. For short-lived agents, cloud plugins (Docker, Kubernetes) create one per build.

## Verify

```sh
./verify.sh
```

It checks that the controller has 0 executors, waits up to 2 minutes for `agent-1` to be online, runs `on-agent`, and checks `Running on agent-1` and the `hostname` output. It also checks that the agent is not published on the host.

## Gotchas

- **Agent offline, `java.net.UnknownHostException`**: `host` does not resolve. Use the service name; both containers must share a network ([Lab 04](../../labs/04-waiting-for-executor/)).
- **`Server rejected the 1 private key(s)`**: the agent does not have the matching public key, or the username is not `jenkins`.
- **Build waits with `‘agent-1’ is offline`** or `There are no nodes with the label ‘linux’`: read the queue tooltip and the node log ([Lab 04](../../labs/04-waiting-for-executor/)).
- **Workspaces are per node.** A file written on `agent-1` is not on the controller. Use `stash` / `unstash` or artifacts to move files between nodes.
- **Agent and controller Java versions** must be compatible. Use the same major version (`jdk21` here).
- **Do not reuse the controller's own SSH key** or put the agent key in a job-scoped credential; `SYSTEM` scope keeps it away from pipelines.

## Try next

- Add `agent-2`: a copy of the `agent-1` service with `hostname: agent-2`, and a second `permanent` node in `jenkins.yaml` with label `linux`. Start two builds at once and see them spread across agents.
- Give `agent-1` a second label (`labelString: "linux java21"`) and change the pipeline to `label 'linux && java21'`.
- `docker compose stop agent-1`, start a build, and watch it wait in the queue. Then `docker compose start agent-1`.
- Set `numExecutors: 1` on the controller in `jenkins.yaml`, reload, and use `agent { label 'built-in' }` to see why people are tempted to keep it.

## Clean up

```sh
docker compose down -v
```
