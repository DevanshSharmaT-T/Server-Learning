# 05 — Pipeline from Git

**Level:** 🟡 Intermediate · **Time:** ~30 min

## Goal

Keep the Jenkinsfile where it belongs: in the application's Git repository. Jenkins clones the repository, reads the Jenkinsfile from it, runs it, and polls for new commits.

## Diagram

```
 ./repo/ ──(docker compose up)──> seed ── git push ──> git-server
 Jenkinsfile, build.sh,           one-shot              git daemon :9418
 test.sh, src/                                          /srv/git/app.git
                                                              │ git://git-server/app.git
                                                              v
                                  ┌─ jenkins ────────────────────────────────────┐
                                  │ job app: "Pipeline script from SCM"          │
                                  │  1. poll every minute: new commit on main?   │
                                  │  2. checkout, read Jenkinsfile               │
                                  │  3. Build > Test > Package > dist/app.tar.gz │
                                  └──────────────────────────────────────────────┘
```

## Files

| File | Purpose |
| --- | --- |
| `repo/` | The application repository: `Jenkinsfile`, `build.sh`, `test.sh`, `src/hello.sh` |
| `git-server/Dockerfile` | Alpine + `git-daemon`, serving `/srv/git` over `git://` |
| `git-server/seed.sh` | Pushes `./repo` into `app.git`, committing only when something changed |
| `casc/jobs.groovy` | Creates job `app` with `cpsScm` (Jenkinsfile from Git) and SCM polling |
| `casc/jenkins.yaml`, `Dockerfile`, `plugins.txt` | Same as usecase 02 |
| `docker-compose.yml` | `git-server`, one-shot `seed`, and `jenkins` (starts after `seed` succeeded) |
| `verify.sh` | Runs job `app`, checks the checkout, the tests and the artifact |

## Run

```sh
docker compose up -d --build
docker compose logs seed          # seed: pushed 1a2b3c4
```

Log in as `admin` / `admin`. Within a minute or two, polling notices the repository and job `app` starts build #1 on its own. Or click **Build Now**.

## Walkthrough

### Pipeline script from SCM

```groovy
pipelineJob('app') {
  definition {
    cpsScm {
      scm {
        git {
          remote { url('git://git-server/app.git') }
          branch('*/main')
        }
      }
      scriptPath('Jenkinsfile')
    }
  }
  properties {
    pipelineTriggers { triggers { pollSCM { scmpoll_spec('* * * * *') } } }
  }
}
```

In the UI this is a Pipeline job with **Definition: Pipeline script from SCM**. Jenkins stores only where the Jenkinsfile is; its content comes from the repository at every build. Changes to the pipeline go through the same review and history as the code.

What happens when a build starts:

1. Jenkins fetches the repository **on the controller** to read `Jenkinsfile` (or with a lightweight checkout, only that file).
2. The pipeline starts; `agent any` gets an executor and a workspace.
3. An implicit **Declarative: Checkout SCM** stage clones the same commit into the workspace. `GIT_COMMIT`, `GIT_BRANCH` and `GIT_URL` are set.
4. The stages run `sh ./build.sh`, `sh ./test.sh` from the checkout.

`sh ./build.sh` instead of `./build.sh`: the scripts work even if the executable bit got lost on the way (common when a repository passes through Windows or a zip file).

### Make a change

```sh
sed -i 's/Hello from app.git/Hello again/' repo/src/hello.sh
docker compose up -d              # re-runs seed, which commits and pushes
```

Within a minute polling starts a new build, and the Test stage fails because `test.sh` expects the old text. Fix `repo/test.sh` the same way, `docker compose up -d` again, and the next build is green. The job page shows each build's commit under **Changes**.

### Polling vs webhooks

`* * * * *` checks the repository every minute. Jenkins warns on the job page: `Do you really mean "every minute" when you say "* * * * *"? Perhaps you meant "H * * * *" to poll once per hour`. Every minute is fine for one lab job; for many jobs use `H/5 * * * *` (the `H` spreads them out).

Real setups use **webhooks**: GitHub, GitLab, Gitea or Bitbucket call Jenkins on every push and the build starts within seconds. Polling remains as a fallback when Jenkins cannot be reached from the Git server.

### `git://` is for labs only

The `git://` protocol has no authentication and no encryption: anyone who reaches port 9418 can read every repository. It is used here because it needs no keys. Real repositories are cloned over **HTTPS** with a token or **SSH** with a key, both stored as Jenkins credentials and referenced in `remote { url(...); credentials('git-ssh-key') }`.

## Verify

```sh
./verify.sh
```

It starts a build of `app` and checks: `SUCCESS`, the checkout of `git://git-server/app.git` in the console, `test: passed`, the archived `dist/app.tar.gz`, `SCMTrigger` in the job's `config.xml`, and that `git-server` is not published.

## Gotchas

- **`ERROR: Couldn't find any revision to build`**: the branch spec does not match. `seed.sh` sets `init.defaultBranch main`; older Git defaults to `master`. Check with `docker compose exec git-server git -C /srv/git/app.git branch`.
- **No polling until the first build.** Jenkins needs one build to know what "new" means. Polling-only jobs created from scratch may need a first **Build Now**.
- **`dubious ownership`** errors from Git happen when the user that owns a repository differs from the user running Git. Here both containers run as root and `seed.sh` sets `safe.directory '*'`.
- **Reading the Jenkinsfile is a checkout too.** If the controller cannot reach the Git server, the build fails before any stage, with the error at the very top of the console.
- **Jenkins and the Git server on the same Compose network** reach each other by service name (`git-server`), never `localhost`.

## Try next

- Look at the polling log: job `app` > **Git Polling Log**.
- Build every branch: replace `pipelineJob('app')` with a `multibranchPipelineJob('app')` (see the Job DSL API viewer). It scans the repository and creates one job per branch that has a Jenkinsfile.
- Replace polling with a cron trigger in the Jenkinsfile itself: `triggers { pollSCM('H/2 * * * *') }`. After the next build, the job's trigger comes from the Jenkinsfile.

## Clean up

```sh
docker compose down -v
```
