# 03 — Your First Pipeline

**Level:** 🟢 Beginner · **Time:** ~25 min

## Goal

Write a declarative pipeline with Build, Test and Archive stages, `options`, `environment` and `post`, and read its result in the Stage View, the console and the archived artifacts.

## Diagram

```
 pipelines/hello-pipeline.Jenkinsfile
        │  read by casc/jobs.groovy (Job DSL) at start / reload
        v
 ┌─ job hello-pipeline ─────────────────────────────────────────┐
 │  Build ──────────> Test ──────────> Archive ──> post         │
 │  writes            grep world       build/*.txt  success /   │
 │  build/greeting.txt                 > artifact   failure /   │
 │                                                  always      │
 └──────────────────────────────────────────────────────────────┘
   runs on the built-in node, workspace /var/jenkins_home/workspace/hello-pipeline
```

## Files

| File | Purpose |
| --- | --- |
| `pipelines/hello-pipeline.Jenkinsfile` | The pipeline |
| `casc/jobs.groovy` | Creates the pipeline job `hello-pipeline` from that file |
| `casc/jenkins.yaml` | Same base configuration as usecase 02 |
| `Dockerfile`, `plugins.txt` | Same as usecase 02 (the image layer is reused) |
| `docker-compose.yml` | Also mounts `./pipelines` read-only at `/var/jenkins_pipelines` |
| `verify.sh` | Runs the pipeline through the API, checks the console and the artifact |

## Run

```sh
docker compose up -d --build
```

Log in at http://localhost:8080 as `admin` / `admin`, open `hello-pipeline`, click **Build Now**.

## Walkthrough

### The pipeline

```groovy
pipeline {
  agent any
  options {
    timeout(time: 5, unit: 'MINUTES')
    timestamps()
    buildDiscarder(logRotator(numToKeepStr: '10'))
  }
  environment {
    GREETING = 'Hello'
  }
  stages {
    stage('Build')   { steps { sh 'mkdir -p build && echo "$GREETING, world" > build/greeting.txt' } }
    stage('Test')    { steps { sh 'grep -q world build/greeting.txt' } }
    stage('Archive') { steps { archiveArtifacts artifacts: 'build/*.txt', fingerprint: true } }
  }
  post {
    success { echo 'Pipeline finished: all stages passed' }
    failure { echo 'Pipeline failed: read the first error above' }
    always  { echo "Build ${env.BUILD_NUMBER} of ${env.JOB_NAME} done" }
  }
}
```

| Block | What it does here |
| --- | --- |
| `agent any` | Run on any node with a free executor: here the built-in node, the only one |
| `timeout` | Abort the build after 5 minutes instead of blocking an executor for ever |
| `timestamps()` | Prefix every console line with the time (plugin `timestamper`) |
| `buildDiscarder` | Keep only the last 10 builds, so the disk does not fill up |
| `environment` | `GREETING` is an environment variable for every `sh` step |
| `stage` | Each one becomes a column in the Stage View with its own time and status |
| `sh '...'` | Runs `/bin/sh -xe` in the workspace. Non-zero exit = stage fails, later stages are skipped |
| `archiveArtifacts` | Copies matching files from the workspace to the controller, kept with the build. `fingerprint` records a checksum so you can trace which build produced a file |
| `post` | Runs after the stages; the condition decides which block |

Quoting: `sh 'echo "$GREETING, world"'` uses **single** quotes on the outside, so the **shell** expands `$GREETING`. In the `always` block, the double-quoted `"Build ${env.BUILD_NUMBER} ..."` is a Groovy string that Groovy fills in before `echo` runs. Both are fine for normal values; for secrets only the first is ([usecase 04](../04-credentials/)).

### Read the result

- **Stage View** (job page): one row per build, one column per stage, green or red, with timings.
- **Console Output** (build page): the full log. Lines like `[Pipeline] { (Build)` mark where a stage starts; `+ grep -q world build/greeting.txt` is a shell command echoed by `-x`.
- **Build Artifacts** (build page): `greeting.txt`, downloadable at `/job/hello-pipeline/<n>/artifact/build/greeting.txt`.
- **Pipeline Overview** / **Pipeline Steps** (build page, names vary by version): every step with its own log.

### Edit, reload, run

The Jenkinsfile is mounted into the container and read by `jobs.groovy`. To change the pipeline:

1. Edit `pipelines/hello-pipeline.Jenkinsfile`.
2. **Manage Jenkins** > **Configuration as Code** > **Reload existing configuration** (Job DSL updates the job).
3. **Build Now**.

[Usecase 05](../05-pipeline-from-git/) does it the usual way: the Jenkinsfile lives in the application's Git repository.

## Verify

```sh
./verify.sh
```

It starts a build, waits for it, and checks: result `SUCCESS`, `Hello, world` in the console, all three stage names, the `post { success }` message, and the archived artifact's content.

## Gotchas

- **The workspace survives between builds.** `build/greeting.txt` from build 1 is still there in build 2. Delete it yourself (`deleteDir()`) or start with a clean step when stale files matter.
- **`sh` runs `/bin/sh`, not bash.** Bash-only syntax (`[[ ]]`, arrays) fails. Use `sh '#!/bin/bash\n...'` or keep scripts POSIX.
- **A failed stage skips the rest**, but `post` still runs. Put clean-up in `post { always { } }` or `cleanup { }`.
- **`archiveArtifacts` with no match fails the build**: `ERROR: No artifacts found that match the file pattern`. Add `allowEmptyArchive: true` if that is acceptable.
- **Parameters in declarative pipelines** (`parameters { }`) only appear after the first run. Jobs created by Job DSL can declare them in `jobs.groovy` instead.

## Try next

- Change the Test stage to `grep -q mars build/greeting.txt`, reload, build. The stage turns red, Archive is skipped, `post { failure }` runs.
- Turn Test into two parallel stages:

  ```groovy
  stage('Test') {
    parallel {
      stage('Contains world') { steps { sh 'grep -q world build/greeting.txt' } }
      stage('Not empty')      { steps { sh 'test -s build/greeting.txt' } }
    }
  }
  ```

- Add `when { expression { env.BUILD_NUMBER.toInteger() % 2 == 0 } }` to Archive: it runs only on even builds.
- Open **Pipeline Syntax** (link on the job page) for the **Snippet Generator**: pick a step, fill the form, copy the generated code.

## Clean up

```sh
docker compose down -v
```
