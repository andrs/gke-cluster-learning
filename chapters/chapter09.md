# Chapter 09 — Scheduling Pods

The scheduler watches for Pods with an empty `nodeName`, picks the best node, and writes that node into `nodeName`. Each kubelet then runs the Pods whose `nodeName` matches its node.

**Placeholders in this chapter**
| Placeholder | Meaning |
|---|---|
| `worker-0` … `worker-3` | Example node names (the example assumes four nodes). |
| `scheduler-round-robin-xxxxxxxxxx-yyyyy` | Pod name of the custom scheduler. |
| `nginx-xxxxxxxxxx-yyyyy` | Pod name of the `nginx` Deployment. |

---

## 1. Schedule Pods on specific nodes with labels (p. 89–92)

### 1.1 Add labels to nodes
Labels two nodes with SSD disks and two with HDD disks, then labels two nodes as having GPUs.

```bash
kubectl label node worker-0 disk=ssd
kubectl label node worker-1 disk=ssd
kubectl label node worker-2 disk=hdd
kubectl label node worker-3 disk=hdd
kubectl label node worker-0 compute=gpu
kubectl label node worker-2 compute=gpu
```
**Expected result:** `node/<name> labeled` for each command.

> ⚠️ **Review:** the source's sample output after `kubectl label node worker-2 compute=gpu` reads `node/worker-1 labeled`. This is a mismatch in the source's output; the command itself labels `worker-2`.

### 1.2 Add node selectors to Pods
This step has no shell command. Set `nodeSelector` in the Pod template: `disk: ssd` makes the Pod schedulable on `worker-0` and `worker-1`, and `disk: ssd` plus `compute: gpu` restricts it to `worker-0`.

### 1.3 Manual scheduling and DaemonSets
This step has no shell command either. A Pod created with `nodeName` already set bypasses the scheduler and is picked up directly by that node's kubelet. DaemonSet Pods are placed by the DaemonSet controller, and `nodeSelector` limits them to a subset of nodes.

---

## 2. Static Pods (p. 94–96)
Static Pods are attached directly to a kubelet. They are declared as files in the directory set by `staticPodPath` in the kubelet configuration.

### 2.1 Find the static Pod directory
`kubectl proxy` serves the Kubernetes API on `http://127.0.0.1:8001`, with your kubectl credentials:
```bash
kubectl proxy
```
In **another terminal**, read the kubelet configuration of `worker-0` through the API:
```bash
curl "http://localhost:8001/api/v1/nodes/worker-0/proxy/configz" \
  | python -m json.tool
```
**Expected result:** JSON containing `"staticPodPath": "/etc/kubernetes/manifests"`.

### 2.2 Create a static Pod
On `worker-0`, write a Pod manifest into the static Pod directory. Back on your machine, the Pod appears with the node name as a suffix (`nginx-worker-0`). If you delete it, the kubelet recreates it immediately.

```bash
gcloud compute ssh worker-0
cat <<EOF | sudo tee /etc/kubernetes/manifests/nginx.yaml
apiVersion: v1
kind: Pod
metadata:
  name: nginx
spec:
  containers:
  - image: nginx
    name: nginx
EOF
kubectl get pods
kubectl delete pod nginx-worker-0
kubectl get pods
```

### 2.3 Remove the static Pod
Removing the manifest from the host makes the kubelet delete the Pod immediately.

```bash
gcloud compute ssh worker-0
sudo rm /etc/kubernetes/manifests/nginx.yaml
```

---

## 3. Resource requests (p. 96–97)
Each time a Pod is scheduled on a node, its CPU and memory requests are subtracted from the node's available capacity. A Pod can't be scheduled on a node that has less available than it requests, so declare requests for all Pods.

`kubectl set resources` sets requests imperatively. The declarative equivalent is `resources.requests` in the container spec.

```bash
kubectl create deployment nginx --image=nginx
kubectl set resources deployment nginx \
  --requests=cpu=0.1,memory=1Gi
```
**Expected result:** `deployment.extensions/nginx resource requirements updated`.

---

## 4. Running multiple schedulers (p. 98–100)
**Prerequisite:** the example scheduler from the `feloy/scheduler-round-robin` GitHub repository, deployed following that repository's instructions. It is for demonstration only, not production.

### 4.1 Check the custom scheduler
Follows the scheduler's logs to confirm it has found the cluster's workers.
```bash
kubectl logs scheduler-round-robin-xxxxxxxxxx-yyyyy -f
```
**Expected result:** `found 2 nodes: [worker-0 worker-1]`.

### 4.2 Check Pod placement and the scheduler events
After you create a Deployment (4 replicas) with `schedulerName: scheduler-round-robin`, `-o wide` shows two Pods on each worker. A Pod's events show which scheduler placed it. Filtering all events on `Scheduled` lists the events created by schedulers.

```bash
kubectl get pods -o wide
kubectl describe pod nginx-xxxxxxxxxx-yyyyy
kubectl get events | grep Scheduled
```
