# 04 — Pods and Kubernetes YAML

**Level:** 🟡 Intermediate · **Time:** ~30 min

## Goal

Group containers into a **pod**: they share one network namespace (one IP, one `localhost`, one set of published ports) and start and stop together. Then describe the pod in Kubernetes YAML and run it with `podman kube play`, the same file format a Kubernetes cluster reads.

## Diagram

```
 ┌─ pod "blog" ─────────────────────────────────────────────────────┐
 │  network namespace (shared): one IP, localhost, port 8080 -> 80  │
 │                                                                  │
 │  infra (catatonit, /pause) ── holds the namespaces               │
 │  web    (nginx)  :80  reads  /usr/share/nginx/html ─┐            │
 │  writer (alpine) every 5 s writes /html/index.html ─┤            │
 │                                     volume "html" (emptyDir) ────┘
 └──────────────────────────────────────────────────────────────────┘
       ^
 curl 127.0.0.1:8080 (on the box)
```

## Files

| File | Purpose |
| --- | --- |
| `Dockerfile` | Same base as every setup here, plus the YAML |
| `docker-compose.yml` | One service, `box` |
| `kube/blog.yaml` | The pod as a Kubernetes `Pod` manifest, copied to `/root/kube/` |
| `verify.sh` | Plays the YAML, checks the pod, removes it again |

## Run

```sh
docker compose up -d --build
docker compose exec box bash
```

## Walkthrough

### A pod by hand

```sh
podman pod create --name shop -p 8080:80
podman run -d --pod shop --name shop-web docker.io/library/nginx:stable-alpine
podman run -d --pod shop --name shop-probe docker.io/library/alpine:3.21 \
  sh -c 'while true; do wget -qO- http://127.0.0.1/ | head -1; sleep 5; done'
podman pod ps
podman ps -a --pod
podman logs shop-probe
curl -s http://127.0.0.1:8080/ | head -4
```

`shop-probe` reaches nginx on **`127.0.0.1`**: same network namespace. Two containers in one pod cannot both listen on port 80.

```
CONTAINER ID  IMAGE                                    ...  NAMES               POD ID        PODNAME
1a2b...       localhost/podman-pause:5.4.2-...         ...  a1b2c3d4e5f6-infra  a1b2c3d4e5f6  shop
...           docker.io/library/nginx:stable-alpine    ...  shop-web            a1b2c3d4e5f6  shop
...           docker.io/library/alpine:3.21            ...  shop-probe          a1b2c3d4e5f6  shop
```

The **infra** container is created with the pod. It runs only a pause process (from `catatonit`) and owns the namespaces, so the others can stop and restart without the pod losing its IP or ports. Podman builds its image locally; nothing is pulled.

Ports belong to the pod:

```sh
podman run -d --pod shop -p 9090:80 docker.io/library/nginx:stable-alpine
# Error: published or exposed ports must be defined when the pod is created: network cannot be configured when it is shared with a pod
```

The whole pod at once:

```sh
podman pod stop shop
podman pod start shop
podman pod logs -f shop       # logs of all containers, Ctrl+C to stop
podman pod top shop
podman pod inspect shop | less
```

### From pod to YAML

```sh
podman kube generate shop -f /root/kube/shop.yaml
less /root/kube/shop.yaml
podman pod rm -f shop
```

The output is a Kubernetes `Pod` with both containers, the port as `hostPort`, and the commands. Podman adds its own annotations; the infra container is not in it, because Kubernetes has its own.

### From YAML to pod

`kube/blog.yaml` is written by hand:

```yaml
spec:
  containers:
    - name: web
      image: docker.io/library/nginx:stable-alpine
      ports:
        - containerPort: 80
          hostPort: 8080
      volumeMounts:
        - { name: html, mountPath: /usr/share/nginx/html, readOnly: true }
    - name: writer
      image: docker.io/library/alpine:3.21
      command: ["sh", "-c"]
      args:
        - while true; do echo "<p>written by ... $(date)</p>" > /html/index.html; sleep 5; done
      volumeMounts:
        - { name: html, mountPath: /html }
  volumes:
    - name: html
      emptyDir: {}
```

```sh
podman kube play /root/kube/blog.yaml
podman pod ps
podman ps --pod --format '{{.Names}} {{.PodName}}'     # blog-web, blog-writer: <pod>-<container>
curl -s http://127.0.0.1:8080/                         # changes every 5 seconds
podman kube down /root/kube/blog.yaml                  # stop and remove pod and containers
```

| Kubernetes field | Podman does |
| --- | --- |
| `hostPort` | Publishes the port on the box (like `-p`) |
| `emptyDir` | An anonymous volume, removed with the pod |
| `persistentVolumeClaim` | A named Podman volume with the claim's name; created if missing, kept after `kube down` |
| `hostPath` | A bind mount |
| `restartPolicy` | The containers' restart policy (default `Always`) |
| `Deployment` with `replicas` | One pod: Podman ignores more replicas |

`podman kube play --replace` recreates a running pod after you edit the file. To run a YAML file at boot, use a Quadlet `.kube` file ([Quadlet anatomy](../../docs/03-quadlet-anatomy.md)).

### Why pods?

- **Sidecars**: a log shipper, a proxy, a metrics exporter next to the app, on `localhost`.
- **One unit**: start, stop and publish ports for a group of containers together.
- **The way to Kubernetes**: test a manifest on one machine with `kube play`, or turn a working pod into a starting point with `kube generate`. Not everything in Kubernetes YAML is supported, and Services, Ingresses and the scheduler do not exist here.

## Verify

```sh
./verify.sh
```

## Gotchas

- **`published or exposed ports must be defined when the pod is created`**: add `-p` to `podman pod create`, not to `podman run --pod`. Recreating the pod is the only way to add a port later.
- **Two containers, one port**: the second gets `bind: address already in use` from its own program, because the pod has a single network namespace.
- **`podman kube play` twice**: fails because the pod exists. Use `--replace`, or `kube down` first.
- **Image names in YAML**: use full names, as everywhere in Podman. A Kubernetes cluster would assume Docker Hub; Podman does not.

## Try next

- `podman pod create --name p2 --share net` shares only the network namespace (the default shares more: `podman pod inspect p2 --format '{{.SharedNamespaces}}'`).
- `podman kube generate --service blog` adds a Kubernetes `Service` to the output.
- Add `restartPolicy: Never` to the YAML, `kube play --replace`, and kill the writer with `podman kill blog-writer`.

## Clean up

```sh
docker compose down -v
```
