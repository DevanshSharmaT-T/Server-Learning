# Solution — Lab 03

## Root cause

The console ends with:

```
org.jenkinsci.plugins.scriptsecurity.sandbox.RejectedAccessException: Scripts not permitted to use new java.io.File java.lang.String
```

The job runs its Jenkinsfile in the **Groovy sandbox** (`sandbox()` in `jobs.groovy`). The sandbox allows only methods on a whitelist. Creating a `java.io.File` is not on it, so the call is rejected and recorded as a **pending signature** under **Manage Jenkins** > **In-process Script Approval**. On the old Jenkins an administrator had approved `new java.io.File java.lang.String` (and probably `getText`), so it worked there.

The approval was hiding a second bug. Pipeline Groovy code runs **on the controller**, in the pipeline engine. `new File(path)` reads the **controller's** file system:

- Here every build runs on the controller, so the path happens to exist.
- As soon as the build moves to an agent ([usecase 06](../../usecases/06-ssh-agents/)), the workspace is on the agent's disk, and `new File(...)` would look for the file on the controller: `FileNotFoundException`, or worse, a stale file from an old build.

Pipeline **steps** such as `readFile`, `writeFile`, `fileExists` and `sh` run wherever the workspace is.

## Fix

```diff
         script {
-          // Worked on the old Jenkins.
-          def text = new File("${env.WORKSPACE}/build/version.properties").text
+          def text = readFile('build/version.properties')
           def version = text.trim().split('=')[1]
           echo "Releasing version ${version}"
           currentBuild.description = "v${version}"
         }
```

```sh
./verify.sh       # reloads casc/, runs the job
```

With the Pipeline Utility Steps plugin, `readProperties file: 'build/version.properties'` returns a map directly (`props.version`). It is not installed here; `readFile` is part of the core pipeline steps.

## Lesson

- `RejectedAccessException: Scripts not permitted to use ...` means "use a pipeline step instead". There is almost always one: `readFile`, `writeFile`, `fileExists`, `findFiles`/`readJSON`/`readYaml` (Pipeline Utility Steps), `sh`.
- **Approving a signature is global.** It allows that method for **every** sandboxed pipeline on the server, written by anyone. Some signatures (file access, `Runtime.exec`, reflection) give a Jenkinsfile author control over the controller. Approve only what you fully understand, and review the approved list regularly.
- **Groovy runs on the controller, steps run on the agent.** Keep logic in Jenkinsfiles thin: let shell scripts in the repository do the work, and use Groovy only to glue steps together.
- Turning off the sandbox for a job (removing `sandbox()`) needs administrator approval of the whole script and has the same risks; do not do it to get around one method.
