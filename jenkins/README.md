# Jenkins

> Self-hosted automation server for CI/CD: builds, tests and deploys your code every time it changes.

## What is it?

Jenkins is a Java server that runs **jobs**. A job is a recipe: fetch the code, run the build, run the tests, archive the result, maybe deploy it. Every run of a job is a **build**, with its own number, console log, result and artifacts.

The modern way to write a job is a **pipeline**: a `Jenkinsfile`, written in a Groovy-based language, that describes stages such as Build, Test and Deploy. The Jenkinsfile usually lives in the same Git repository as the code, so the CI process is reviewed and versioned like everything else.

A Jenkins installation has two kinds of machines:

- The **controller** serves the web UI and the REST API, stores configuration and build history in `JENKINS_HOME`, schedules work, and runs the Groovy part of every pipeline.
- **Agents** do the actual work: they check out code and run `sh` steps. An agent can be a VM reached over SSH, a container started for one build, or a Kubernetes pod.

Almost everything beyond the core is a **plugin**: Git support, pipelines, credentials, SSH agents, Docker agents, Configuration as Code. That is Jenkins' biggest strength (it integrates with nearly anything) and its biggest maintenance cost (plugins need updating and sometimes conflict).

This repo uses the official image `jenkins/jenkins:lts-jdk21` (long-term support line, Java 21).

## Why use it?

- **Self-hosted and free**: your code, secrets and build machines stay on your infrastructure
- **Runs anything a shell can run**: any language, any toolchain, any target
- **Pipelines as code**: the `Jenkinsfile` is versioned next to the code ([usecase 05](usecases/05-pipeline-from-git/))
- **Distributed builds**: add agents for capacity, operating systems or special hardware ([usecase 06](usecases/06-ssh-agents/))
- **Throwaway build environments** with Docker agents ([usecase 07](usecases/07-docker-agents/))
- **Configuration as Code**: the whole server described in YAML, so `JENKINS_HOME` becomes rebuildable ([usecase 02](usecases/02-configuration-as-code/))
- Huge plugin ecosystem and a long track record: many companies run it, so you will meet it at work

## When NOT to use it

- Your code already lives on GitHub or GitLab and you do not want to run and patch a server: GitHub Actions or GitLab CI give you hosted pipelines with less upkeep.
- You want a lighter, container-native CI that you still host yourself: Woodpecker or Drone are smaller and simpler.
- Everything you run is on Kubernetes and you want pipelines as Kubernetes resources: Argo Workflows or Tekton fit that model better.
- You cannot commit time to upgrades. An unpatched Jenkins with old plugins, reachable from the internet, is a common way into a company network.

New to containers? Start with [docker/](../docker/).

## 5-minute quick start

```sh
docker run --rm -d --name jenkins -p 8080:8080 jenkins/jenkins:lts-jdk21
docker logs -f jenkins          # wait for "Jenkins is fully up and running", then Ctrl+C
docker exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword
```

Open http://localhost:8080, paste the password, choose **Install suggested plugins**, create an admin user, then **New Item** > **Freestyle project** > **Build Steps** > **Execute shell** > `echo hello` > **Build Now**. The console log of build #1 shows `hello` and `Finished: SUCCESS`.

`--rm` and no volume: everything is gone after `docker stop jenkins`. [Usecase 01](usecases/01-first-jenkins/) does the same with a named volume.

**Memory:** the controller needs about 1-2 GB of RAM. Give Docker at least 2 GB free for usecases 01-06 and more for usecase 07 and lab 05, which also run a Docker daemon and build containers. The first `docker compose up --build` downloads plugins and takes a few minutes; later builds reuse the cache.

## Learning path

| Step | Read / run | Level |
| --- | --- | --- |
| 1 | [Install](docs/01-install.md) | 🟢 |
| 2 | [Core concepts](docs/02-core-concepts.md) | 🟢 |
| 3 | [Usecase 01 — Your first Jenkins](usecases/01-first-jenkins/) | 🟢 |
| 4 | [Config anatomy](docs/03-config-anatomy.md) | 🟢 |
| 5 | [Usecase 02 — Configuration as Code](usecases/02-configuration-as-code/) | 🟢 |
| 6 | [Lab 01 — CasC won't load](labs/01-casc-wont-load/) | 🟢 |
| 7 | [Usecase 03 — Your first pipeline](usecases/03-first-pipeline/) | 🟢 |
| 8 | [Usecase 04 — Credentials](usecases/04-credentials/) | 🟡 |
| 9 | [Lab 02 — No valid crumb](labs/02-no-valid-crumb/) | 🟡 |
| 10 | [Usecase 05 — Pipeline from Git](usecases/05-pipeline-from-git/) | 🟡 |
| 11 | [Lab 03 — Scripts not permitted](labs/03-script-not-permitted/) | 🟡 |
| 12 | [Operations](docs/04-operations.md) | 🟡 |
| 13 | [Usecase 06 — SSH agents](usecases/06-ssh-agents/) | 🔴 |
| 14 | [Lab 04 — Waiting for an executor](labs/04-waiting-for-executor/) | 🔴 |
| 15 | [Usecase 07 — Docker agents](usecases/07-docker-agents/) | 🔴 |
| 16 | [Lab 05 — Cannot connect to Docker](labs/05-cannot-connect-to-docker/) | 🔴 |
| 17 | [Troubleshooting](docs/05-troubleshooting.md) | 🔴 |

## Usecases

| # | Usecase | Level |
| --- | --- | --- |
| 01 | [Your first Jenkins](usecases/01-first-jenkins/) | 🟢 |
| 02 | [Configuration as Code](usecases/02-configuration-as-code/) | 🟢 |
| 03 | [Your first pipeline](usecases/03-first-pipeline/) | 🟢 |
| 04 | [Credentials](usecases/04-credentials/) | 🟡 |
| 05 | [Pipeline from Git](usecases/05-pipeline-from-git/) | 🟡 |
| 06 | [SSH agents](usecases/06-ssh-agents/) | 🔴 |
| 07 | [Docker agents](usecases/07-docker-agents/) | 🔴 |

Planned: multibranch pipelines, shared libraries, webhooks from a Git server, Kubernetes agents, backup and restore, matrix builds, Prometheus metrics.

## Labs

| # | Lab | Level |
| --- | --- | --- |
| 01 | [CasC won't load](labs/01-casc-wont-load/) | 🟢 |
| 02 | [No valid crumb](labs/02-no-valid-crumb/) | 🟡 |
| 03 | [Scripts not permitted](labs/03-script-not-permitted/) | 🟡 |
| 04 | [Waiting for an executor](labs/04-waiting-for-executor/) | 🔴 |
| 05 | [Cannot connect to Docker](labs/05-cannot-connect-to-docker/) | 🔴 |

All usecases and labs publish the UI on http://localhost:8080, so run one at a time. Every image built in this section is named `learn-jenkins/...`, so you can list and remove them all at once:

```sh
docker images --filter reference='learn-jenkins/*'
docker image rm $(docker images -q --filter reference='learn-jenkins/*')
```

See also: [cheatsheet](cheatsheet.md) · [resources](resources.md)
