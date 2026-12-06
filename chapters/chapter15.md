# Chapter 15 — Upgrading the Cluster

A cluster is upgraded in two phases: first the control plane nodes, then the worker nodes. You can upgrade to the next minor release, or to any later patch release of the current minor. For example, from 1.18.6 you can go to 1.18.p (p ≥ 7) or 1.19.x, but not 1.20.x. The examples upgrade from 1.18.6 to 1.19.0.

**Placeholder:** `$NODENAME` is the name of the node you are maintaining.

---

## 1. Upgrade the controller (p. 185–187)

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

## 2. Upgrade the workers (p. 188–189)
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

## 3. Upgrade the operating system (p. 189)
Before rebooting a node for maintenance (for example a kernel or hardware upgrade), drain it. This evicts its Pods (those managed by a ReplicaSet are rescheduled elsewhere) and marks it unschedulable. After maintenance, uncordon it.

```bash
kubectl drain $NODENAME --ignore-daemonsets
kubectl uncordon $NODENAME
```

---

## 4. Back up a cluster (p. 190)
After installing the cluster, back up `/etc/kubernetes/pki/ca.crt` and `/etc/kubernetes/pki/ca.key` (the source gives no command for this). Then take regular etcd snapshots: save one inside the etcd Pod and copy it to your machine.

```bash
kubectl exec -it -n kube-system etcd-controller \
   sh -- -c "ETCDCTL_API=3 etcdctl snapshot save snapshot.db \
   --cacert /etc/kubernetes/pki/etcd/server.crt \
   --cert /etc/kubernetes/pki/etcd/ca.crt \
   --key /etc/kubernetes/pki/etcd/ca.key"
kubectl cp -n kube-system etcd-controller:snapshot.db snapshot.db
```
**Expected result:** `Snapshot saved at snapshot.db`.

> ⚠️ **Review:** the certificate flags look swapped: `--cacert` points to `server.crt`, while `--cert` points to `ca.crt` and `--key` to `ca.key`. Kept exactly as in the source; verify the paths before relying on this backup.

---

## 5. Restore a cluster (p. 190–191)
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
