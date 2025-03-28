# Lab 04 — Waiting for an Executor

**Level:** 🔴 Advanced · **Time:** ~25 min

## Scenario

Over the weekend the team moved builds off the old build server onto a new SSH agent, `agent-1`, and set the controller's executors to 0 "for security". Since Monday, every build of `build` sits in the queue for ever. Nobody gets an error; the build just never starts.

## Start

```sh
docker compose up -d --build
./verify.sh       # fails after a few minutes
```

Log in at http://localhost:8080 as `admin` / `admin` and click **Build Now** on `build`. Watch the **Build Queue** panel on the left.

## Your task

Make `./verify.sh` pass: the `build` job runs on `agent-1` and succeeds.

Constraints:

1. The controller keeps `numExecutors: 0`.
2. You may fix the Jenkinsfile or the node configuration in `casc/jenkins.yaml`, whichever you think is right. Both are accepted.

`verify.sh` reloads `casc/` before building. After a reload, if `agent-1` still shows offline, open **Nodes** > **agent-1** and click **Launch agent**, or run `docker compose restart jenkins`.

When `verify.sh` fails, it leaves a build waiting in the queue. Cancel it with the **x** next to it in the Build Queue panel.

## Useful commands

```sh
curl -s -u admin:admin http://localhost:8080/queue/api/json | grep -o '"why":"[^"]*"'
curl -s -u admin:admin 'http://localhost:8080/computer/api/json?tree=computer[displayName,offline,assignedLabels[name]]' -g
docker compose exec jenkins getent hosts agent-1
docker compose exec jenkins getent hosts agent
```

In the UI: **Manage Jenkins** > **Nodes** > **agent-1** > **Log**.

## Hints

<details><summary>Hint 1</summary>

Hover over the queued build, or read `why` from the queue API. Then open **Nodes**. There are two separate problems: one in the node, one in what the job asks for.

</details>

<details><summary>Hint 2</summary>

The node log of `agent-1` shows an `UnknownHostException`. What host name does the launcher use, and what is the agent container called on the Compose network?

</details>

<details><summary>Hint 3</summary>

In `casc/jenkins.yaml` set `host: agent-1`. Then the agent comes online, but the build still waits: `There are no nodes with the label ‘docker’`. Change `label 'docker'` to `label 'linux'` in the Jenkinsfile, or add `docker` to the node's `labelString`.

</details>

Solution: [SOLUTION.md](SOLUTION.md)
