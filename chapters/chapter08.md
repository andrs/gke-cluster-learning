# Chapter 08 — Application Self-Healing

A Pod is scheduled on a specific node. If that node can no longer host it, a bare Pod is **not** restarted on another node. Controllers (Chapter 05) and probes make an application self-healing.

**Prerequisite:** a cluster with more than one worker (for example the Chapter 01 cluster with `worker-0` and `worker-1`).

---

## 1. A bare Pod does not survive a node drain (p. 79–80)
Runs a Pod and shows which node it is on. Then drains that node (`--force` is needed because the Pod isn't managed by a controller), checks that the Pod is gone, and makes the node schedulable again.

```bash
kubectl run nginx --image=nginx
kubectl get pods -o wide
kubectl drain worker-0 --force
kubectl get pods
kubectl uncordon worker-0
```
**Expected result:** after the drain, `kubectl get pods` returns `No resources found`. The Pod was evicted and not recreated anywhere.

---

## 2. Controller to the rescue (p. 80–81)
The same experiment with a Deployment: after the node is drained, the controller recreates the Pod on another node.

```bash
kubectl create deployment nginx --image=nginx
kubectl get pods -o wide
kubectl drain worker-0
kubectl get pods -o wide
```
**Expected result:** the first listing shows the Pod on `worker-0`; after the drain, a new Pod is `Running` on `worker-1`.

> Note: the source does not uncordon `worker-0` after this second drain.

---

## 3. Liveness probes (p. 81–86)
A liveness probe can make an HTTP request, execute a command, or open a TCP connection. If the kubelet fails the probe a given number of times, it restarts the container in the same Pod. Probes can only be declared in the manifest (declarative form). A **readiness** probe instead controls whether the Pod is listed as a backend of matching Services.

Each command below shows the Pod events after you apply the source's example Pod manifest.

### 3.1 HTTP request probe (p. 83)
**Prerequisite:** Pod `nginx` with an `httpGet` probe on `/healthz`, port 80. nginx answers 404 on that path, so the probe fails.
```bash
kubectl describe pod nginx
```
**Expected result:** events show `Liveness probe failed: HTTP probe failed with statuscode: 404` (x3), then `Container nginx failed liveness probe, will be restarted`.

### 3.2 Command probe (p. 85)
**Prerequisite:** Pod `postgres` with an `exec` probe running `psql ... -U unknownUser -c "select 1"`. That user doesn't exist, so the probe fails.
```bash
kubectl describe pod postgres
```
**Expected result:** `Liveness probe failed: ... role "unknownUser" does not exist`, then the container is restarted.

### 3.3 TCP connection probe (p. 86)
**Prerequisite:** Pod `postgres` with a `tcpSocket` probe on port 5433. Postgres listens on 5432, so the connection fails.
```bash
kubectl describe pod postgres
```
**Expected result:** `Liveness probe failed: dial tcp ...:5433: connect: connection refused`, then the container is restarted.

The commands in 3.2 and 3.3 are identical, but each checks a different Pod manifest, so both are kept.

---

## 4. Resource limits and QoS classes (p. 86–87)
This section has no shell commands. The QoS class depends on requests and limits:
- **Guaranteed**: every container has requests and limits for CPU and memory, and limits equal requests.
- **Burstable**: at least one container has a request or a limit.
- **Best Effort**: no requests or limits at all.

When a node runs out of memory, the kubelet evicts Best Effort Pods first, then Burstable, then Guaranteed.
