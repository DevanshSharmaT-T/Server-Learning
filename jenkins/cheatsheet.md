# Jenkins Cheatsheet

## Docker one-liners

```sh
docker compose up -d --build                                              # build image, start
docker compose logs -f jenkins                                            # follow the controller log
docker compose exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword   # unlock password (wizard only)
docker compose restart jenkins                                            # restart the container
docker compose exec jenkins bash                                          # shell as user jenkins
docker compose exec -u root jenkins bash                                  # shell as root
docker compose exec jenkins jenkins-plugin-cli --list                     # installed plugins
docker compose down -v                                                    # remove everything, including JENKINS_HOME

# Back up the named volume to ./jenkins_home-<date>.tgz (stop or quiet down first)
docker run --rm -v <project>_jenkins_home:/var/jenkins_home:ro -v "$PWD":/backup alpine \
  tar czf /backup/jenkins_home-$(date +%F).tgz --exclude=workspace --exclude=war -C /var/jenkins_home .
```

## Useful URLs

| URL | What |
| --- | --- |
| `/manage` | Manage Jenkins |
| `/manage/configureSecurity` | Security settings |
| `/manage/log/all` | System log |
| `/manage/systemInfo` | System properties, environment, plugins |
| `/computer/` | Nodes and their executors |
| `/computer/<node>/log` | Agent connection log |
| `/pluginManager/` | Plugins |
| `/configuration-as-code/` | JCasC: view, reload, documentation |
| `/plugin/job-dsl/api-viewer/index.html` | Job DSL API reference |
| `/script` | Script console (admin only, full control of the controller) |
| `/scriptApproval/` | In-process Script Approval |
| `/env-vars.html` | Environment variables available in builds |
| `/job/<job>/pipeline-syntax/` | Snippet Generator and Declarative Directive Generator |
| `/whoAmI/api/json` | Who you are logged in as |
| `/crumbIssuer/api/json` | Get a CSRF crumb |
| `/safeRestart`, `/restart` | Restart (POST) |
| `/quietDown`, `/cancelQuietDown` | Prepare for shutdown (POST) |

## REST API with curl

```sh
J=http://localhost:8080
AUTH=admin:<api-token>                     # API token: no crumb needed

curl -s -u $AUTH "$J/api/json?pretty=true"
curl -sg -u $AUTH "$J/api/json?tree=jobs[name,color]"
curl -s -u $AUTH -X POST "$J/job/app/build"
curl -s -u $AUTH -X POST "$J/job/app/buildWithParameters?VERSION=1.2.3"
curl -s -u $AUTH "$J/job/app/lastBuild/api/json?tree=number,result,building,duration"
curl -s -u $AUTH "$J/job/app/lastBuild/consoleText"
curl -s -u $AUTH "$J/job/app/lastBuild/logText/progressiveText?start=0"    # incremental log
curl -s -u $AUTH -X POST "$J/job/app/42/stop"
curl -s -u $AUTH "$J/job/app/config.xml" > app.xml                          # export a job
curl -s -u $AUTH "$J/queue/api/json" | grep -o '"why":"[^"]*"'             # why builds wait
curl -s -u $AUTH -X POST "$J/configuration-as-code/reload"                  # re-apply JCasC
```

With a **password** instead of a token, POSTs need a crumb **and** its session cookie:

```sh
JAR=$(mktemp)
CRUMB=$(curl -s -u admin:admin -c "$JAR" "$J/crumbIssuer/api/json" | sed -n 's/.*"crumb":"\([^"]*\)".*/\1/p')
curl -s -u admin:admin -b "$JAR" -H "Jenkins-Crumb: $CRUMB" -X POST "$J/job/app/build"
```

## jenkins-cli.jar

```sh
curl -sO http://localhost:8080/jnlpJars/jenkins-cli.jar
alias jcli='java -jar jenkins-cli.jar -s http://localhost:8080/ -auth admin:<api-token>'
jcli help
jcli who-am-i
jcli list-jobs
jcli build app -f -v                 # wait for the build, stream the log
jcli console app                     # log of the last build
jcli get-job app > app.xml
jcli create-job app2 < app.xml
jcli list-plugins
jcli safe-restart
```

## jenkins-plugin-cli

```sh
jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt     # install a list (Dockerfile)
jenkins-plugin-cli --plugins git:5.7.0 docker-workflow                  # by name, optional version
jenkins-plugin-cli --list                                               # installed
jenkins-plugin-cli --available-updates --plugin-file plugins.txt        # what could be updated
```

## Declarative Jenkinsfile skeleton

```groovy
pipeline {
  agent { label 'linux' }
  options {
    timeout(time: 30, unit: 'MINUTES')
    timestamps()
    buildDiscarder(logRotator(numToKeepStr: '20'))
    disableConcurrentBuilds()
  }
  environment {
    APP = 'myapp'
  }
  stages {
    stage('Build') { steps { sh './build.sh' } }
    stage('Test') {
      steps { sh './test.sh' }
      post { always { junit allowEmptyResults: true, testResults: 'reports/*.xml' } }
    }
    stage('Deploy') {
      when { branch 'main' }
      steps { sh './deploy.sh' }
    }
  }
  post {
    failure { echo "Failed: ${env.BUILD_URL}" }
    cleanup { deleteDir() }
  }
}
```

## Common steps

```groovy
sh 'make test'                                         // shell; non-zero exit fails the step
sh(script: 'git rev-parse --short HEAD', returnStdout: true).trim()
sh(script: 'test -f x', returnStatus: true)            // exit code instead of failing
echo "Building ${env.BUILD_NUMBER}"
dir('frontend') { sh 'npm ci' }                        // run in a subdirectory
withCredentials([string(credentialsId: 'token', variable: 'TOKEN')]) { sh 'curl -H "Authorization: Bearer $TOKEN" ...' }
withCredentials([usernamePassword(credentialsId: 'reg', usernameVariable: 'U', passwordVariable: 'P')]) { sh 'echo "$P" | docker login -u "$U" --password-stdin' }
stash name: 'dist', includes: 'dist/**'                // move files between nodes
unstash 'dist'
archiveArtifacts artifacts: 'dist/*.tar.gz', fingerprint: true
junit 'reports/**/*.xml'                               // test results; failures = UNSTABLE
timeout(time: 5, unit: 'MINUTES') { sh './slow.sh' }
retry(3) { sh './flaky.sh' }
input message: 'Deploy to production?', ok: 'Deploy'   // wait for a person
def text = readFile 'version.txt'
writeFile file: 'out.txt', text: "build ${env.BUILD_NUMBER}\n"
if (fileExists('package.json')) { sh 'npm ci' }        // inside script { }
deleteDir()                                            // empty the current directory
```

Parallel stages:

```groovy
stage('Tests') {
  parallel {
    stage('Unit') { steps { sh './unit.sh' } }
    stage('Lint') { steps { sh './lint.sh' } }
  }
}
```

## `when` conditions

```groovy
when { branch 'main' }
when { not { branch 'main' } }
when { environment name: 'DEPLOY', value: 'true' }
when { expression { params.DEPLOY } }
when { changeset 'docs/**' }
when { tag 'v*' }
when { anyOf { branch 'main'; branch 'release/*' } }
when { beforeAgent true; branch 'main' }       // skip before allocating an agent
```

## Built-in environment variables

| Variable | Example |
| --- | --- |
| `BUILD_NUMBER` | `42` |
| `BUILD_URL` | `http://localhost:8080/job/app/42/` |
| `JOB_NAME` | `app` (with folders: `team/app`) |
| `WORKSPACE` | `/home/jenkins/agent/workspace/app` |
| `NODE_NAME` | `agent-1` (`built-in` on the controller) |
| `JENKINS_URL` | `http://localhost:8080/` |
| `GIT_COMMIT` | Full SHA of the checked-out commit (Git SCM) |
| `GIT_BRANCH` | `origin/main` |
| `BRANCH_NAME` | `main` (multibranch pipelines only) |
| `CHANGE_ID` | Pull request number (multibranch, PR builds) |

Full list on your server: `/env-vars.html`.

## Configuration as Code snippets

```yaml
jenkins:
  systemMessage: "Managed by JCasC: do not edit in the UI"
  numExecutors: 0
  securityRealm:
    local:
      allowsSignup: false
      users:
        - id: admin
          password: ${JENKINS_ADMIN_PASSWORD}
  authorizationStrategy:
    loggedInUsersCanDoAnything:
      allowAnonymousRead: false
  nodes:
    - permanent:
        name: agent-1
        labelString: linux
        remoteFS: /home/jenkins/agent
        numExecutors: 2
        launcher:
          SSHLauncher:
            host: agent-1
            port: 22
            credentialsId: agent-ssh-key

credentials:
  system:
    domainCredentials:
      - credentials:
          - string:
              id: deploy-token
              scope: GLOBAL
              secret: ${readFile:/run/secrets/deploy_token}
          - usernamePassword:
              id: registry-login
              scope: GLOBAL
              username: ci-bot
              password: ${REGISTRY_PASSWORD}
          - basicSSHUserPrivateKey:
              id: agent-ssh-key
              scope: SYSTEM
              username: jenkins
              privateKeySource:
                directEntry:
                  privateKey: ${readFile:/keys/id_ed25519}

unclassified:
  location:
    url: https://jenkins.example.com/

jobs:
  - file: /var/jenkins_conf/jobs.groovy
```

Variables: `${VAR}`, `${VAR:-default}`, `${readFile:/path}`, `${readFileBase64:/path}`, `^${VAR}` (literal, not substituted).

## Job DSL snippets

```groovy
folder('team')

pipelineJob('team/app') {
  definition {
    cpsScm {
      scm { git { remote { url('https://git.example.com/team/app.git'); credentials('git-token') }; branch('*/main') } }
      scriptPath('Jenkinsfile')
    }
  }
  properties { pipelineTriggers { triggers { pollSCM { scmpoll_spec('H/5 * * * *') } } } }
}

pipelineJob('inline') {
  definition { cps { script(new File('/var/jenkins_pipelines/inline.Jenkinsfile').text); sandbox() } }
}
```
