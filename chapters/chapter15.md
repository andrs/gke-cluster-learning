# Chapter 15 — Upgrading the Cluster

A cluster is upgraded in two phases: first the control plane nodes, then the worker nodes. You can upgrade to the next minor release, or to any later patch release of the current minor. For example, from 1.18.6 you can go to 1.18.p (p ≥ 7) or 1.19.x, but not 1.20.x. The examples upgrade from 1.18.6 to 1.19.0.

**Placeholder:** `$NODENAME` is the name of the node you are maintaining.

> ⚠️ **Which cluster are you on?** Sections 1–5 are for the **kubeadm cluster from Chapter 01**, which has VMs named `controller`, `worker-0`, and so on. On the **GKE cluster** created by `gke-installation.sh` (`andres-gke`), Google runs the control plane, so there is no `controller` VM and `kubeadm` is not used. Running `gcloud compute ssh controller` there fails with `The resource '.../instances/controller' was not found`. For GKE, use [Section 6](#6-upgrading-a-gke-cluster) instead.

**Names used in this chapter:**

| What | kubeadm cluster (Sections 1–5) | GKE cluster (Section 6) |
|---|---|---|
| Control plane | VM `controller` | managed by Google (no VM) |
| Worker nodes | VMs `worker-0`, `worker-1` | `gke-andres-gke-default-pool-<id>-<suffix>` (from `kubectl get nodes`) |
| etcd Pod | `etcd-controller` | none |
| Zone | `us-west1-c` (Chapter 01) | `europe-southwest1-a` |
| Node pool | — | `default-pool` |
| kubectl context | from the merged kubeconfig (Chapter 03) | `andres-gke` |
| SSH firewall rule | — | `andres-gke-allow-iap-ssh` (IAP range `35.235.240.0/20`) |

To see which VMs exist in the current project: `gcloud compute instances list`.

---

## 1. Upgrade the controller

### 1.1 Install the new kubeadm
Shows the available kubeadm versions, installs `1.19.0-00` (the package was held in Chapter 01, hence `--allow-change-held-packages`), holds it again, and checks the version.

```bash
gcloud compute ssh controller
sudo apt update && apt-cache policy kubeadm
sudo apt update && \
   sudo apt-get install \
   -y --allow-change-held-packages \
   kubeadm=1.19.0-00
sudo apt-mark hold kubeadm
kubeadm version -o short
```
**Expected result:** `v1.19.0`.

### 1.2 Drain the controller and check the upgrade plans
```bash
kubectl drain controller --ignore-daemonsets \
   --delete-local-data
sudo kubeadm upgrade plan
```
**Expected result:** the plan lists the current and available versions of each component. kubelet must be upgraded manually afterwards.

### 1.3 Apply the upgrade and make the node schedulable again
```bash
sudo kubeadm upgrade apply v1.19.0
kubectl uncordon controller
```
**Expected result:** `SUCCESS! Your cluster was upgraded to "v1.19.0".`

### 1.4 Upgrade kubelet and kubectl on the controller
```bash
sudo apt-get update && \
   sudo apt-get install \
   -y --allow-change-held-packages \
   kubelet=1.19.0-00 kubectl=1.19.0-00
sudo apt-mark hold kubelet kubectl
kubectl get nodes
```
**Expected result:** `controller` shows `v1.19.0`; the workers still show `v1.18.6`.

---

## 2. Upgrade the workers
**Repeat for each worker.** Drain the node from your machine, then connect to it, upgrade kubeadm, upgrade the node configuration, and upgrade kubelet and kubectl. Finally, uncordon it from your machine.

```bash
kubectl drain worker-0 --ignore-daemonsets
gcloud compute ssh worker-0
sudo apt update && \
   sudo apt-get install \
   -y --allow-change-held-packages \
   kubeadm=1.19.0-00
sudo apt-mark hold kubeadm
kubeadm version -o short
sudo kubeadm upgrade node
sudo apt-get update && \
   sudo apt-get install \
   -y --allow-change-held-packages \
   kubelet=1.19.0-00 kubectl=1.19.0-00
sudo apt-mark hold kubelet kubectl
kubectl uncordon worker-0
kubectl get nodes
```
**Expected result:** `kubeadm upgrade node` reports `The configuration for this node was successfully updated!`. After all workers are done, every node shows `v1.19.0`.

---

## 3. Upgrade the operating system
Before rebooting a node for maintenance (for example a kernel or hardware upgrade), drain it. This evicts its Pods (those managed by a ReplicaSet are rescheduled elsewhere) and marks it unschedulable. After maintenance, uncordon it.

```bash
kubectl drain $NODENAME --ignore-daemonsets
kubectl uncordon $NODENAME
```

---

## 4. Back up a cluster
After installing the cluster, back up `/etc/kubernetes/pki/ca.crt` and `/etc/kubernetes/pki/ca.key` (the original example gives no command for this). Then take regular etcd snapshots: save one inside the etcd Pod and copy it to your machine.

```bash
kubectl exec -it -n kube-system etcd-controller \
   sh -- -c "ETCDCTL_API=3 etcdctl snapshot save snapshot.db \
   --cacert /etc/kubernetes/pki/etcd/server.crt \
   --cert /etc/kubernetes/pki/etcd/ca.crt \
   --key /etc/kubernetes/pki/etcd/ca.key"
kubectl cp -n kube-system etcd-controller:snapshot.db snapshot.db
```
**Expected result:** `Snapshot saved at snapshot.db`.

> ⚠️ **Review:** the certificate flags look swapped: `--cacert` points to `server.crt`, while `--cert` points to `ca.crt` and `--key` to `ca.key`. Kept exactly as in the original example; verify the paths before relying on this backup.

---

## 5. Restore a cluster
**Prerequisites:**
1. Reinstall the controller by following Chapter 01, **stopping before `kubeadm init`**.
2. Copy `ca.crt` and `ca.key` into `/etc/kubernetes/pki` with the right permissions (`ca.key` readable by root only).
3. Put `snapshot.db` in `/mnt`.

### 5.1 Check the CA files and restore the etcd snapshot
`ls -l` checks the restored CA files. The `docker run` command uses the `etcd-amd64:3.1.12` image to restore the snapshot, then moves the restored data into `/var/lib/etcd`.

```bash
ls -l /etc/kubernetes/pki/
docker run --rm \
   -v '/mnt:/backup' \
   -v '/var/lib/etcd:/var/lib/etcd' \
   --env ETCDCTL_API=3 \
   'k8s.gcr.io/etcd-amd64:3.1.12' \
   /bin/sh -c \
    "etcdctl snapshot restore /backup/snapshot.db ; mv /default.etcd/member/ /var/lib/etcd/"
```
**Expected result:** `ls -l` shows `ca.crt` (`-rw-r--r--`) and `ca.key` (`-rw-------`), both owned by root.

### 5.2 Install the control plane again
The same `kubeadm init` as in Chapter 01, plus `--ignore-preflight-errors=DirAvailable--var-lib-etcd` so kubeadm accepts the already-populated etcd directory.

```bash
gcloud config set compute/zone us-west1-c # or your selected zone
KUBERNETES_PUBLIC_ADDRESS=$(gcloud compute instances describe controller \
  --zone $(gcloud config get-value compute/zone) \
  --format='get(networkInterfaces[0].accessConfigs[0].natIP)')
sudo kubeadm init \
  --pod-network-cidr=10.244.0.0/16 \
  --ignore-preflight-errors=NumCPU \
  --apiserver-cert-extra-sans=$KUBERNETES_PUBLIC_ADDRESS \
  --ignore-preflight-errors=DirAvailable--var-lib-etcd
```

---

## 6. Upgrading a GKE cluster
This is the GKE version of Sections 1–5, for the `andres-gke` cluster created by `gke-installation.sh`. The upgrade still happens in two phases, control plane first and then the nodes, but `gcloud` does the work instead of `kubeadm`. GKE moves nodes up one minor version at a time and cordons, drains, and replaces each node for you.

**Variables:**

```bash
export CLUSTER_NAME=andres-gke
export ZONE=europe-southwest1-a
export NODE_POOL=default-pool
```

> ℹ️ The cluster is on the `regular` release channel with `--enable-autoupgrade`, so GKE also upgrades it automatically. Manual upgrades are optional, and you can only pick versions that the channel offers.

### 6.1 Check the current and available versions
```bash
gcloud container clusters describe $CLUSTER_NAME --zone $ZONE \
  --format="table(currentMasterVersion,currentNodeVersion,releaseChannel.channel)"
gcloud container get-server-config --zone $ZONE \
  --flatten="channels" --filter="channels.channel=REGULAR" \
  --format="yaml(channels.channel,channels.defaultVersion,channels.validVersions)"
gcloud container operations list --zone $ZONE --sort-by=~startTime --limit=5
kubectl get nodes
```
**Expected result:** the current control plane and node versions (for example `1.36.6-gke.1146000`) and the versions you can upgrade to. Pick a target from `validVersions`. It can be at most one minor version above the current one.

> ℹ️ If `gcloud container clusters list` shows `RECONCILING`, or `operations list` shows an `UPGRADE_MASTER` or `UPGRADE_NODES` operation as `RUNNING`, an auto-upgrade is already in progress. Wait for it to finish before you start a manual upgrade.

### 6.2 Upgrade the control plane
Takes the place of Sections 1.1–1.3. There's no node to drain. The API server may be briefly unavailable on a zonal cluster.

```bash
export TARGET_VERSION=<version from 6.1>
gcloud container clusters upgrade $CLUSTER_NAME --zone $ZONE \
  --master --cluster-version $TARGET_VERSION
```
**Expected result:** `Upgrading andres-gke...done.` `gcloud container clusters describe` shows the new `currentMasterVersion`. The nodes still show the old version.

### 6.3 Upgrade the nodes
Takes the place of Sections 1.4 and 2. GKE upgrades the nodes one at a time (surge upgrade): it creates a new node, cordons and drains an old one, and deletes it. Leave out `--cluster-version` to match the control plane version.

```bash
gcloud container clusters upgrade $CLUSTER_NAME --zone $ZONE \
  --node-pool $NODE_POOL
kubectl get nodes -w
```
**Expected result:** the nodes are replaced one by one. Each old node shows `Ready,SchedulingDisabled` while it drains. A replaced node can keep the same name, so look at the `VERSION` column and a reset `AGE` rather than the name. At the end, every node shows the new version.

### 6.4 Node maintenance (drain, SSH, uncordon)
Takes the place of Section 3. Node names come from `kubectl get nodes`. The nodes are private (no external IP), so SSH has to go through IAP. `gke-installation.sh` creates the matching firewall rule, `andres-gke-allow-iap-ssh`.

```bash
export NODENAME=$(kubectl get nodes -o jsonpath='{.items[0].metadata.name}')
kubectl drain $NODENAME --ignore-daemonsets --delete-emptydir-data
gcloud compute ssh $NODENAME --zone $ZONE --tunnel-through-iap
kubectl uncordon $NODENAME
```
**Expected result:** the node shows `Ready,SchedulingDisabled` after the drain and `Ready` after the uncordon.

> ℹ️ On current kubectl, `--delete-local-data` has been renamed to `--delete-emptydir-data`. GKE nodes run Container-Optimized OS, which is updated by node upgrades and not by `apt`.

### 6.5 Backup and restore
Takes the place of Sections 4–5. On GKE, etcd and the cluster CA are managed by Google. There's no `etcd-controller` Pod, and you can't take or restore an etcd snapshot. To back up workloads and persistent volumes, use **Backup for GKE**, or export your manifests (for example with `kubectl get -o yaml` or from Git).

```bash
kubectl get pods -n kube-system | grep etcd || echo "No etcd Pod: control plane is managed by GKE"
```
**Expected result:** `No etcd Pod: control plane is managed by GKE`.
