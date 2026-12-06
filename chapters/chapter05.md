# Chapter 05 — The Workloads

The Pod is the smallest deployable unit in a Kubernetes cluster; it contains one or more containers. Pods are rarely used alone: controllers run them with specific policies.
- **ReplicaSet** keeps a given number of Pod replicas running.
- **Deployment** gives declarative updates for Pods and ReplicaSets.
- **StatefulSet** manages Pods that use stateful resources.
- **DaemonSet** runs a copy of a Pod on all or some nodes.
- **Job** starts Pods and makes sure they complete.
- **CronJob** creates Jobs on a time-based schedule.

All controllers follow the **reconcile loop**: they keep watching their objects and adjust the cluster until the actual state matches the specs.

**Placeholders / example files:** `simple.yaml` and `job-parallel.yaml` are manifests shown in the source (not reproduced here). Write them first.

---

## 1. Run a Pod (p. 23–24)

### 1.1 Imperatively, and generate its YAML template
The first command runs a Pod named `nginx`. Adding `--dry-run=client -o yaml` creates nothing; it prints the YAML template you would need to write to create the same Pod.

```bash
kubectl run nginx --image=nginx
kubectl run nginx --image=nginx --dry-run=client -o yaml
```
**Expected result:** `pod/nginx created` for the first command; a Pod manifest for the second.

### 1.2 From a simplified template
Creates the Pod from `simple.yaml`, a template trimmed to the required fields (`apiVersion`, `kind`, `metadata.name`, and one container with `name` and `image`).

```bash
kubectl apply -f simple.yaml
```

---

## 2. Update and rollback a Deployment (p. 31–35)
A Deployment manages one ReplicaSet per revision of its Pod template. The active ReplicaSet has a positive replica count; the others are scaled to zero. You roll back by switching the Pod template to an earlier revision. Run the commands below in order.

### 2.1 Create the Deployment and check its status and history
```bash
kubectl create deployment nginx --image=nginx:1.10
kubectl rollout status deployment nginx
kubectl rollout history deployment nginx
```
**Expected result:** `deployment "nginx" successfully rolled out`; history shows revision 1 with `CHANGE-CAUSE <none>`.

### 2.2 Update the image and record the change cause
`kubectl set image` changes the container image and creates a new revision. The change cause is empty by default. The `--record` flag stores the command that made the change.

```bash
kubectl set image deployment nginx nginx=nginx:1.11
kubectl rollout history deployment nginx
kubectl set image deployment nginx nginx=nginx:1.12 --record
kubectl rollout history deployment nginx
```
**Expected result:** revision 3 shows `kubectl set image deployment nginx nginx=nginx:1.12 --record=true` as its change cause.

### 2.3 Set the change cause with an annotation
Another way is to set the `kubernetes.io/change-cause` annotation after the rollout.

```bash
kubectl set image deployment nginx nginx=nginx:1.13
kubectl annotate deployment nginx \
  kubernetes.io/change-cause="update to revision 1.13" \
  --record=false --overwrite=true
kubectl rollout history deployment nginx
```
**Expected result:** revision 4 shows `update to revision 1.13`.

### 2.4 Edit the Deployment spec
Opens the Deployment in your editor. The source example adds an environment variable `FOO=bar` to the container. Saving and quitting deploys a new revision. `kubectl describe` then confirms the new Pod has the variable, and the annotation records the change cause.

```bash
kubectl edit deployment nginx
kubectl describe pod -l app=nginx
kubectl annotate deployment nginx \
  kubernetes.io/change-cause="add FOO environment variable" \
  --record=false --overwrite=true
kubectl rollout history deployment nginx
```
**Expected result:** `describe` shows `FOO: bar` under `Environment`; history shows revision 5 `add FOO environment variable`.

### 2.5 Roll back
`rollout undo` rolls back the last rollout. The previous revision (4) disappears from the history and comes back as revision 6. `--to-revision` rolls back to a specific revision; revision 3 (image `nginx:1.12`) becomes revision 7. Finally, list the ReplicaSets: there is one per revision, and only the active one has replicas.

```bash
kubectl rollout undo deployment nginx
kubectl rollout history deployment nginx
kubectl rollout undo deployment nginx --to-revision=3
kubectl rollout history deployment nginx
kubectl get replicaset
```

> ⚠️ **Review:** the history output printed in the source after the undo (p. 35) labels revision 5 as `add FOO envvar`, while the annotation set in 2.4 was `add FOO environment variable`. This is an inconsistency in the source's sample output, not in the commands.

---

## 3. Jobs (p. 38–43)
The Job controller runs one or more Pods and waits for a given number of them to finish successfully. A Pod that exits in error is replaced until it succeeds or until `spec.backoffLimit` retries are reached.

### 3.1 Run one Pod to completion (p. 39)
**Prerequisite:** the `a-job` Job from the source is applied (`bash` image running `sleep 1; exit 0`, `restartPolicy: Never`).

```bash
kubectl get pods
kubectl get jobs
kubectl get jobs a-job -o yaml
```
**Expected result:** Pod status `Completed`, Job `COMPLETIONS 1/1`, and `status.succeeded: 1` with a `Complete` condition.

### 3.2 A Job that always fails (p. 40)
**Prerequisite:** the `a-job-failing` Job from the source is applied (exits with status 1, `backoffLimit: 3`).

```bash
kubectl get pods
kubectl get jobs a-job-failing -o yaml
```
**Expected result:** four Pods in `Error` (one plus three retries); the Job status shows `failed: 4` and the reason `BackoffLimitExceeded`.

### 3.3 Run several Pods until one completes (p. 41)
With `spec.parallelism` set (4 in the example) and no `spec.completions`, the controller runs that many Pods in parallel and replaces failed Pods until one succeeds. It then waits for the others to finish and marks the Job succeeded. `kubectl get pods -w` watches the Pods change.

```bash
kubectl apply -f job-parallel.yaml && kubectl get pods -w
```

### 3.4 Run several Pods until several complete (p. 43)
With `spec.completions` (4) and `spec.parallelism` (4), the controller never runs more Pods in parallel than there are completions left.

```bash
kubectl apply -f job-parallel.yaml && kubectl get pods -w
```
This is the same command as in 3.3, applied to a **different** `job-parallel.yaml` (with `completions: 4`), so it is kept as a separate step.

> ⚠️ **Review:** the source manifests for both `job-parallel.yaml` variants have indentation problems (for example `restartPolicy` and `parallelism` misplaced on p. 41, and `template: spec:` on one line on p. 43). Check the YAML before applying.

---

## 4. CronJob schedule format (p. 44–46)
This section has no shell commands. A CronJob needs `jobTemplate` and `schedule` (cron format: minute, hour, day of month, month, day of week). Examples from the source: `10 2 * * *` (every day at 2:10 AM), `30 3 * * 0` (Sundays at 3:30 AM), `*/15 7,8,9 * * *` (every 15 minutes from 7 AM to 10 AM, 10 AM excluded). See `kubectl create cronjob` in Chapter 16.
