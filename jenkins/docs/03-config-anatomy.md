# Config Anatomy

A Jenkins setup in this repo is made of four kinds of files:

| File | Read by | Decides |
| --- | --- | --- |
| `Dockerfile` + `plugins.txt` | `docker build` | Jenkins version and plugins |
| `casc/jenkins.yaml` | Configuration as Code plugin, at startup | Security, users, credentials, agents, global settings |
| `casc/jobs.groovy` | Job DSL plugin, called from `jenkins.yaml` | Which jobs exist |
| `Jenkinsfile` | Pipeline plugin, at every build | What a job does |

## Jenkinsfile (declarative pipeline)

```groovy
pipeline {
  agent any                                    // (1) where to run

  options {                                    // (2) job-wide behaviour
    timeout(time: 10, unit: 'MINUTES')
    timestamps()
    buildDiscarder(logRotator(numToKeepStr: '20'))
    disableConcurrentBuilds()
  }

  environment {                                // (3) env vars for every step
    APP = 'hello'
    REGISTRY = credentials('registry-login')   //     sets REGISTRY_USR and REGISTRY_PSW too
  }

  parameters {                                 // (4) inputs for "Build with Parameters"
    booleanParam(name: 'DEPLOY', defaultValue: false, description: 'Deploy after tests')
  }

  triggers {                                   // (5) automatic starts
    pollSCM('H/5 * * * *')
  }

  stages {                                     // (6) the work, in order
    stage('Build') {
      steps {
        sh './build.sh'
      }
    }
    stage('Test') {
      parallel {                               // (7) stages at the same time
        stage('Unit')        { steps { sh './test-unit.sh' } }
        stage('Integration') { steps { sh './test-integration.sh' } }
      }
    }
    stage('Deploy') {
      when { expression { params.DEPLOY } }    // (8) run only if...
      agent { label 'deploy' }                 //     a stage can pick its own agent
      steps {
        sh './deploy.sh'
      }
    }
  }

  post {                                       // (9) after all stages
    always   { archiveArtifacts artifacts: 'dist/**', allowEmptyArchive: true }
    success  { echo 'All good' }
    failure  { echo 'Something broke' }
  }
}
```

| # | Section | Notes |
| --- | --- | --- |
| 1 | `agent` | `any` = any node with a free executor. `none` = no default, each stage declares its own. `{ label 'linux' }` = a node with that label. `{ docker { image 'node:22-alpine' } }` = a container (needs `docker-workflow`) |
| 2 | `options` | `timeout` (abort hanging builds), `timestamps` (needs `timestamper`), `buildDiscarder` (keep the disk in check), `retry(3)`, `skipDefaultCheckout()` |
| 3 | `environment` | Plain values or `credentials('<id>')`. Allowed at top level and in a stage |
| 4 | `parameters` | `string`, `booleanParam`, `choice`, `password`. Read as `params.NAME`. **Note:** the job only becomes parameterized after it has run once with this Jenkinsfile |
| 5 | `triggers` | `cron`, `pollSCM`, `upstream` |
| 6 | `stages` / `stage` / `steps` | Each `stage` appears as a column in the Stage View. `steps` holds the actual steps |
| 7 | `parallel` | Nested stages running at the same time, each on its own executor if they declare an agent |
| 8 | `when` | `branch 'main'`, `environment name: 'X', value: 'y'`, `expression { ... }`, `changeset 'src/**'`, combined with `allOf` / `anyOf` / `not` |
| 9 | `post` | Conditions: `always`, `success`, `failure`, `unstable`, `aborted`, `changed`, `fixed`, `regression`, `cleanup` (runs last) |

Groovy code that is not a step (variables, loops, `if`) goes inside a `script { }` block within `steps`.

### Quotes in `sh`: single vs double

Groovy interpolates `${...}` and `$NAME` in **double-quoted** strings before the shell ever sees them. Single-quoted strings are passed to the shell as they are, and the **shell** expands the variables.

```groovy
environment { GREETING = 'Hello' }

sh 'echo "$GREETING, world"'      // shell expands $GREETING     (preferred)
sh "echo '${GREETING}, world'"    // Groovy expands it first     (works, but see below)
sh "echo \$HOME"                  // escaped: the shell expands $HOME
```

For **secrets** this matters a lot:

```groovy
withCredentials([string(credentialsId: 'deploy-token', variable: 'TOKEN')]) {
  sh 'curl -H "Authorization: Bearer $TOKEN" https://example.com'   // good
  sh "curl -H 'Authorization: Bearer ${TOKEN}' https://example.com"  // bad
}
```

The bad version puts the secret into the command line Groovy builds, where it can leak (process list, error messages), and Jenkins warns: `Warning: A secret was passed to "sh" using Groovy String interpolation, which is insecure.`

Multi-line shell: `sh '''...'''` (no interpolation) or `sh """..."""` (Groovy interpolation).

## jenkins.yaml (Configuration as Code)

```yaml
jenkins:                                   # (1) core settings: Manage Jenkins > System / Security / Nodes
  systemMessage: "Configured by JCasC"
  numExecutors: 2                          #     executors on the built-in node
  securityRealm:                           #     who can log in
    local:
      allowsSignup: false
      users:
        - id: admin
          password: ${JENKINS_ADMIN_PASSWORD}
  authorizationStrategy:                   #     what they may do
    loggedInUsersCanDoAnything:
      allowAnonymousRead: false
  nodes:                                   #     agents (usecase 06)
    - permanent:
        name: agent-1
        # ...

credentials:                               # (2) the credentials store (usecase 04)
  system:
    domainCredentials:
      - credentials:
          - string:
              id: deploy-token
              scope: GLOBAL
              secret: ${readFile:/run/secrets/deploy_token}

security:                                  # (3) security settings that are not in "jenkins:"
  scriptApproval:
    approvedSignatures: []

unclassified:                              # (4) settings of plugins and global config pages
  location:
    url: http://localhost:8080/

tool:                                      # (5) Global Tool Configuration (JDKs, Maven, Git)
  git:
    installations:
      - name: Default
        home: git

jobs:                                      # (6) Job DSL scripts to run (needs job-dsl)
  - file: /var/jenkins_conf/jobs.groovy
```

The YAML mirrors the UI: every field on a configuration page has a key. You do not have to guess them:

- **Manage Jenkins** > **Configuration as Code** > **View Configuration** exports the current server as YAML. Change something in the UI, export, copy the part you need.
- **Documentation** on the same page (or `/configuration-as-code/reference`) lists every key the installed plugins support.

Unknown keys are **errors**, not warnings: a typo stops Jenkins from starting ([Lab 01](../labs/01-casc-wont-load/)).

### Where JCasC finds the file

The environment variable `CASC_JENKINS_CONFIG` points to a file, a directory (all `*.yaml` in it), or a URL. This repo sets `CASC_JENKINS_CONFIG=/var/jenkins_conf/jenkins.yaml` in the `Dockerfile` and mounts `./casc` there read-only.

### Variables

| Syntax | Value |
| --- | --- |
| `${NAME}` | Environment variable `NAME`, or the Docker secret file `/run/secrets/NAME` |
| `${NAME:-default}` | `default` when `NAME` is not set |
| `${readFile:/path/file}` | Contents of a file (a key, a token) |
| `${readFileBase64:/path/file}` | Same, base64-encoded (for binary files such as keystores) |
| `^${NAME}` | A literal `${NAME}`, not substituted. Needed when a value must contain `${...}` itself |

An **unset** variable becomes an **empty string**, with only a log line: `Found unresolved variable ... Will default to empty string`. For a password that means an empty password ([Lab 01](../labs/01-casc-wont-load/)).

### Reloading

JCasC applies the file on every start. To apply edits without a restart: **Manage Jenkins** > **Configuration as Code** > **Reload existing configuration**, or `POST /configuration-as-code/reload`. The verify scripts in this section do the latter.

JCasC sets what the file says. It does not remove things that are not in the file (for example a job created by hand stays).

## jobs.groovy (Job DSL)

```groovy
pipelineJob('hello-pipeline') {
  description('Created by casc/jobs.groovy')
  definition {
    cps {
      script(new File('/var/jenkins_pipelines/hello-pipeline.Jenkinsfile').text)
      sandbox()
    }
  }
}
```

| Method | Creates |
| --- | --- |
| `job('name')` / `freeStyleJob('name')` | Freestyle job |
| `pipelineJob('name')` | Pipeline job. `definition { cps { script(...) } }` = inline Jenkinsfile, `definition { cpsScm { ... } }` = Jenkinsfile from Git ([usecase 05](../usecases/05-pipeline-from-git/)) |
| `multibranchPipelineJob('name')` | Multibranch pipeline |
| `folder('name')` | Folder |

JCasC runs Job DSL scripts with full rights (not in the sandbox), so `new File(...)` works **here**, on the controller, at configuration time. Inside a Jenkinsfile it does not ([Lab 03](../labs/03-script-not-permitted/)). `sandbox()` decides how the **pipeline** created by this job runs: in the Groovy sandbox. Keep it.

Every method and option is listed in the API viewer: **Manage Jenkins** > **Job DSL API Reference** (`/plugin/job-dsl/api-viewer/index.html`), or online at <https://jenkinsci.github.io/job-dsl-plugin/>.

## plugins.txt and jenkins-plugin-cli

```
# One plugin per line. No version means "latest compatible with this Jenkins".
configuration-as-code
git:5.7.0                  # pinned version
```

```Dockerfile
COPY plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt
```

`jenkins-plugin-cli` resolves dependencies, downloads everything from the update center at `docker build` time, and fails the build if a plugin needs a newer Jenkins. Other useful forms:

```sh
jenkins-plugin-cli --plugins docker-workflow           # one or more plugins by name
jenkins-plugin-cli --list                              # what is installed
jenkins-plugin-cli --available-updates --plugin-file plugins.txt
```

The short name of a plugin is the last part of its URL on <https://plugins.jenkins.io/>, for example `ssh-slaves` for "SSH Build Agents".

## Java options and system properties

| Variable | Applies to |
| --- | --- |
| `JAVA_OPTS` | The Java process that runs Jenkins. The official JCasC examples set `-Djenkins.install.runSetupWizard=false` here |
| `JENKINS_JAVA_OPTS` | Same, preferred by the image for controller-only JVM options such as `-Xmx2g` |
| `JENKINS_OPTS` | Arguments to Jenkins itself, e.g. `--httpPort=8081`, `--prefix=/jenkins` |

Useful system properties (`-D...` in `JAVA_OPTS`):

| Property | Effect |
| --- | --- |
| `jenkins.install.runSetupWizard=false` | Skip the setup wizard and the unlock page |
| `hudson.model.DirectoryBrowserSupport.CSP=...` | Content Security Policy for archived HTML reports |
| `user.timezone=Europe/Berlin` | Time zone for build timestamps and cron triggers |
| `-Xmx2g` | Maximum Java heap |

The full list is in the handbook: <https://www.jenkins.io/doc/book/managing/system-properties/>.
