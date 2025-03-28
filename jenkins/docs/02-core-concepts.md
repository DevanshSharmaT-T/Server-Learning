# Core Concepts

## The big picture

```
                ┌─ controller ─────────────────────────────┐
 browser ──────>│ web UI + REST API      :8080             │
 Git push ─────>│ scheduler + build queue                  │
 curl / CLI ───>│ pipeline Groovy (CPS) engine             │
                │ JENKINS_HOME: config, jobs, history,     │
                │               plugins, credentials       │
                └──────┬──────────────────┬────────────────┘
                       │ SSH / inbound    │ Docker API
                ┌──────v──────┐    ┌──────v──────────────┐
                │ agent-1     │    │ build container     │
                │ label linux │    │ python:3.13-alpine  │
                │ workspace/  │    │ (one per stage)     │
                └─────────────┘    └─────────────────────┘
```

## Controller, agents, nodes, executors, labels

| Term | Meaning |
| --- | --- |
| **Controller** | The Jenkins server itself (formerly called "master"). Serves the UI, stores state, schedules builds |
| **Agent** | Another machine or container that runs builds for the controller (formerly "slave"). It runs a small Java process, `agent.jar`, which talks to the controller |
| **Node** | Any machine that can run builds: every agent, plus the controller itself, which appears as the **Built-In Node** |
| **Executor** | One build slot on a node. A node with 2 executors runs 2 builds (or pipeline `node` blocks) at the same time |
| **Label** | A tag on a node, such as `linux`, `docker` or `arm64`. A pipeline asks for `agent { label 'linux' }` and Jenkins picks any free node with that label |

When no node with a matching label has a free executor, the build waits in the **build queue** with a reason such as `Waiting for next available executor` ([Lab 04](../labs/04-waiting-for-executor/)).

**Builds on the controller.** The built-in node can have executors, which is convenient for learning (usecases 01-05 use it). In production set its executors to **0**: a build that runs on the controller can read `JENKINS_HOME`, including encrypted credentials and the keys that decrypt them. [Usecase 06](../usecases/06-ssh-agents/) moves every build to an agent.

### How agents connect

| Method | Direction | Needs |
| --- | --- | --- |
| **SSH** (plugin `ssh-slaves`) | Controller connects to the agent on port 22 | SSH server and Java on the agent, a private key credential on the controller |
| **Inbound** (formerly JNLP) | Agent connects to the controller, on TCP port 50000 or over **WebSocket** on 8080 | Used when the controller cannot reach the agent (firewalls, NAT) |
| **Cloud** (Docker, Kubernetes, EC2 plugins) | Controller creates an agent per build and removes it afterwards | A cloud plugin and an API to call |
| **Docker agents in a pipeline** (plugin `docker-workflow`) | An existing node runs `docker run` for a stage | Docker CLI on that node, a daemon it can reach ([usecase 07](../usecases/07-docker-agents/)) |

## Jobs and builds

A **job** (also called an **item** or **project**) is a configured task. Each run of a job is a **build**, numbered 1, 2, 3, ... with a result:

| Result | Meaning |
| --- | --- |
| `SUCCESS` | All steps passed |
| `UNSTABLE` | Ran to the end, but tests failed (set by test reporters such as `junit`) |
| `FAILURE` | A step failed |
| `ABORTED` | Stopped by a user or a timeout |
| `NOT_BUILT` | A stage was skipped |

Job types you will meet:

| Type | Description |
| --- | --- |
| **Freestyle** | Configured by clicking in the UI: SCM, triggers, build steps, post-build actions. Simple, but the config lives only in Jenkins |
| **Pipeline** | Defined by a Jenkinsfile, either pasted into the job or read from SCM |
| **Multibranch Pipeline** | Scans a repository and creates one pipeline job per branch (and pull request) that has a Jenkinsfile |
| **Folder** | Groups jobs; credentials and permissions can be scoped to it |

## Workspace

Each job gets a **workspace** directory on the node where it runs: `/var/jenkins_home/workspace/<job>` on the controller, `<remoteFS>/workspace/<job>` on an agent. The SCM checkout lands there and `sh` steps run there. Workspaces are **not** cleaned between builds unless you ask (`cleanWs()` from the Workspace Cleanup plugin, or `deleteDir()`). Anything you want to keep must be **archived** as an artifact.

## Pipelines

A **Jenkinsfile** describes the pipeline. There are two syntaxes:

| | Declarative | Scripted |
| --- | --- | --- |
| Starts with | `pipeline { ... }` | `node { ... }` |
| Structure | Fixed sections: `agent`, `stages`, `post`, `environment`, ... | Free-form Groovy |
| Validation | Syntax checked before the build starts | Errors appear when the line runs |
| Use it for | Almost everything. Recommended | Unusual control flow. Inside declarative, use a `script { }` block instead |

```groovy
pipeline {
  agent any
  stages {
    stage('Build') { steps { sh 'make' } }
    stage('Test')  { steps { sh 'make test' } }
  }
  post { always { junit 'reports/*.xml' } }
}
```

Every block is explained in [Config anatomy](03-config-anatomy.md#jenkinsfile-declarative-pipeline).

### Where pipeline code runs

This trips up almost everyone:

- The **Groovy** in a Jenkinsfile (variables, `if`, string building, `new File(...)`) runs **on the controller**, inside the pipeline engine.
- **Steps** such as `sh`, `readFile`, `writeFile` and `archiveArtifacts` run **on the node that holds the workspace**, usually an agent.

So `new File('build/version.txt').text` reads the **controller's** disk, never the agent's workspace. Use `readFile 'build/version.txt'` ([Lab 03](../labs/03-script-not-permitted/)).

The engine also saves the pipeline's state after every step (it is "CPS-transformed") so builds can survive a controller restart. A side effect is that some Groovy features behave differently; keep logic in Jenkinsfiles simple and put real work in shell scripts.

### The Groovy sandbox and script approval

Pipelines run in a **sandbox** that allows only whitelisted Groovy methods. Anything else fails with `RejectedAccessException: Scripts not permitted to use ...` and shows up for an administrator under **Manage Jenkins** > **In-process Script Approval**. Approving a signature allows it for **every** pipeline on the server. Prefer a pipeline step that does the same job.

## Plugins

Jenkins core does very little alone: Git, Pipeline, credentials, SSH agents, Docker support and Configuration as Code are all plugins. Plugins depend on other plugins and on a minimum Jenkins version. Installing one often pulls in five more.

| Plugin (short name) | Gives you |
| --- | --- |
| `workflow-aggregator` | Pipeline (declarative + scripted) and its standard steps |
| `git` | Git checkout and polling |
| `credentials-binding` | `withCredentials` |
| `ssh-slaves` | SSH agents ("SSH Build Agents") |
| `docker-workflow` | `agent { docker { ... } }` in pipelines |
| `configuration-as-code` | JCasC: Jenkins configured from YAML |
| `job-dsl` | Jobs created from Groovy scripts |
| `timestamper` | `timestamps()` in console logs |

Keep the list short: every plugin is code that runs with full rights on the controller and has to be updated.

## Credentials

The **credentials store** keeps secrets encrypted in `JENKINS_HOME`. Jobs refer to them by **ID** and never contain the secret itself.

| Kind | Used for |
| --- | --- |
| Secret text | Tokens, API keys |
| Username with password | Registries, HTTP Git, services |
| SSH Username with private key | Git over SSH, SSH agents |
| Secret file | Kubeconfigs, service account JSON |
| Certificate | Client certificates |

Credentials have a **scope**: `GLOBAL` (usable by jobs) or `SYSTEM` (only Jenkins itself, for example to connect an SSH agent). Pipelines bind them with `withCredentials` or `credentials()`, and Jenkins **masks** the value as `****` in the console log ([usecase 04](../usecases/04-credentials/)).

## Triggers: polling vs webhooks

| Trigger | How it works | Trade-off |
| --- | --- | --- |
| **Poll SCM** | Jenkins asks the Git server "anything new?" on a cron schedule, e.g. `H/5 * * * *` | Simple, works behind firewalls; delay up to the interval; load on both sides |
| **Webhook** | The Git server calls Jenkins on every push | Instant and cheap; Jenkins must be reachable from the Git server |
| **Cron** (`triggers { cron('H 2 * * *') }`) | Builds on a schedule, change or not | Nightly builds, periodic jobs |
| **Upstream** | Build after another job finishes | Simple chains |
| **Manual / API** | **Build Now**, or a `POST` to `/job/<name>/build` | Releases, scripts ([Lab 02](../labs/02-no-valid-crumb/)) |

`H` in a cron spec means "a hash-based value for this job", so 100 jobs with `H/5` do not all start at the same second.

## Artifacts

Files you keep from a build: `archiveArtifacts artifacts: 'dist/*.tar.gz'`. They are copied to the controller (`jobs/<job>/builds/<n>/archive/`) and downloadable at `/job/<job>/<n>/artifact/<path>`. Store large or long-lived artifacts in a real artifact repository instead.

## JENKINS_HOME

Everything Jenkins knows is plain files in one directory:

```
/var/jenkins_home/
  config.xml                    global configuration
  *.xml                         plugin and system settings
  credentials.xml               encrypted credentials
  secrets/                      master.key and keys that decrypt credentials: protect it
  jobs/<job>/config.xml         job definition
  jobs/<job>/builds/<n>/        build log, result, archived artifacts
  plugins/                      installed plugins (.jpi + unpacked)
  users/                        user accounts and API tokens
  nodes/                        agent definitions
  workspace/                    workspaces of builds on the controller
  war/                          unpacked Jenkins web app
```

Back up `config.xml`, `*.xml`, `jobs/` (without workspaces), `users/`, `nodes/`, `secrets/` and `credentials.xml` together: credentials are useless without `secrets/` ([Operations](04-operations.md#backups)).

## Configuration as Code

Clicking through **Manage Jenkins** works, but the result is a pile of XML nobody reviews. The **Configuration as Code** plugin (JCasC) reads a YAML file at startup and applies it: security, users, credentials, agents, tool settings. The **Job DSL** plugin creates jobs from Groovy scripts, and JCasC can run those scripts too.

With both, a Jenkins server is described entirely by files in Git:

```
Dockerfile + plugins.txt    which Jenkins and which plugins
casc/jenkins.yaml           how it is configured
casc/jobs.groovy            which jobs exist
Jenkinsfile                 what each job does (in the app's repository)
```

`JENKINS_HOME` then only holds history, and a broken server can be rebuilt from scratch in minutes. Usecases 02-07 all work this way.
