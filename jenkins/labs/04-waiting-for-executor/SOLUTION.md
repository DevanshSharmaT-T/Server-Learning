# Solution — Lab 04

## Root cause

The build waits because **no online node with the requested label** exists. Two independent bugs cause that.

### 1. The agent never connects

```yaml
        launcher:
          SSHLauncher:
            host: agent
```

The agent container is the Compose service `agent-1` (also its `hostname`). There is no host called `agent` on the network, so every connection attempt fails. The node log shows:

```
java.net.UnknownHostException: agent
```

`agent-1` stays offline, and the queue says `‘agent-1’ is offline` or `All nodes of label ‘linux’ are offline`.

### 2. The job asks for a label nobody has

```groovy
  agent { label 'docker' }
```

The old build server was labelled `docker`. The new node has `labelString: linux`. Even with `agent-1` online, the queue says:

```
Still waiting to schedule task
There are no nodes with the label ‘docker’
```

Because the controller has 0 executors, there is no fallback: the build waits for ever. Nothing marks this as an error, which is why nobody got an alert.

## Fix

```diff
 # casc/jenkins.yaml
           SSHLauncher:
-            host: agent
+            host: agent-1
```

and either

```diff
 // pipelines/build.Jenkinsfile
-  agent { label 'docker' }
+  agent { label 'linux' }
```

or, if the agent really provides Docker and you want the label to say so:

```diff
 # casc/jenkins.yaml
-        labelString: linux
+        labelString: "linux docker"
```

```sh
./verify.sh       # reloads casc/, waits for agent-1, runs the build
```

Cancel the old queued build from the Build Queue panel.

Which fix is right? Labels should describe **capabilities** (`linux`, `docker`, `arm64`, `gpu`), and a node should have a capability label only if it has that capability. This agent image has no Docker, so changing the Jenkinsfile is the honest fix here.

## Lesson

- A build that "hangs" before its first stage is in the **queue**, not running. The queue tells you why: hover over the item, or `GET /queue/api/json` and read `why`.
- Check the chain: label in the Jenkinsfile, nodes with that label, node online, free executor. Node problems are explained in the node's **Log**.
- Use the Compose **service name** (or a real DNS name) for `host`, and verify from the controller with `getent hosts <name>`.
- Alert on builds queued longer than a few minutes. A build that waits for ever produces no error to alert on.
- Monitor offline agents and queue length (`/computer/api/json`, `/queue/api/json`, or the Prometheus metrics plugin). A silent queue is the most common Jenkins outage nobody notices.
