# Lab 03 — Scripts Not Permitted

**Level:** 🟡 Intermediate · **Time:** ~20 min

## Scenario

The `release-notes` pipeline reads the version number from a file produced by the build and labels the build with it. It "worked on the old Jenkins". On the new, freshly configured Jenkins it fails in the **Read version** stage every time.

A colleague found a button that makes the error go away and asks whether they should click it.

## Start

```sh
docker compose up -d --build
./verify.sh       # fails
```

Log in at http://localhost:8080 as `admin` / `admin`, run `release-notes`, open the console.

## Your task

Make `./verify.sh` pass: the build succeeds, prints `Releasing version 1.4.2`, and has the description `v1.4.2`.

Constraints:

1. Keep `sandbox()` in `casc/jobs.groovy`.
2. Do **not** approve anything under **Manage Jenkins** > **In-process Script Approval**.
3. Fix `pipelines/release-notes.Jenkinsfile`. `verify.sh` reloads the configuration, so your edit is picked up automatically.

## Useful commands

```sh
curl -s -u admin:admin http://localhost:8080/job/release-notes/lastBuild/consoleText | tail -30
```

- Pipeline steps reference: http://localhost:8080/job/release-notes/pipeline-syntax/ (**Snippet Generator**)
- **Manage Jenkins** > **In-process Script Approval**: look, but do not approve

## Hints

<details><summary>Hint 1</summary>

Read the exception at the end of the console. Which Java class and constructor is the sandbox refusing? What did someone probably click on the old Jenkins?

</details>

<details><summary>Hint 2</summary>

Even if it were allowed, `new File(...)` would run in the pipeline's Groovy engine, which lives on the **controller**. Is that where the workspace is in general? Find a pipeline **step** that reads a file from the workspace.

</details>

<details><summary>Hint 3</summary>

Replace `new File("${env.WORKSPACE}/build/version.properties").text` with `readFile('build/version.properties')`. Paths given to `readFile` are relative to the workspace.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
