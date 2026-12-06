# Chapter 12 — Persistent Volumes

A **persistent volume (PV)** is a storage resource provisioned by cluster administrators, manually or automatically. It declares its **capabilities** (access modes, capacity, storage class, volume mode) and its **implementation** (local, NFS, cloud storage, and so on). Pods use PVs through **PersistentVolumeClaims (PVCs)**: a claim asks for capabilities, and Kubernetes binds it to a matching PV whatever its implementation.

**Placeholders**
| Name | Meaning |
|---|---|
| `172.25.52.106` | IP of the Filestore instance in the source's example. Use the `ipAddresses` value from `gcloud filestore instances describe`. |
| `auto-pvc.yaml` | The PVC manifest shown in the source (`disk-rwo-10g`, `ReadWriteOnce`, 10Gi). |

---

## 1. Create an NFS persistent volume manually (p. 157–159)

### 1.1 Create an NFS volume with Google Cloud Filestore
Creates a Standard-tier Filestore instance with a 1 TB share `vol1` on the `kubernetes-cluster` network, then describes it to get its IP address.

```bash
gcloud filestore instances create nfs-server \
   --project=$(gcloud config get-value project) \
   --zone=$(gcloud config get-value compute/zone) \
   --tier=STANDARD \
   --file-share=name="vol1",capacity=1TB \
   --network=name="kubernetes-cluster"
gcloud filestore instances describe nfs-server \
   --project=$(gcloud config get-value project) \
   --zone=$(gcloud config get-value compute/zone)
```
**Expected result:** `state: READY`. **Note the IP address** under `networks[].ipAddresses`.

### 1.2 Install the NFS drivers on the workers
**Repeat on each worker** so the nodes can mount NFS filesystems.
```bash
gcloud compute ssh worker-0
sudo apt-get -y update
sudo apt-get -y install nfs-common
```

### 1.3 Test the mount from a worker
```bash
gcloud compute ssh worker-0
sudo mkdir /mnt/nfs
sudo mount 172.25.52.106:/vol1 /mnt/nfs
ls /mnt/nfs
sudo umount /mnt/nfs
```
**Expected result:** `ls` shows `lost+found`.

Next, the source defines the `pv-nfs` PersistentVolume (access modes RWO/ROX/RWX, 1Ti, `nfs` server and path). Access modes: **ReadWriteOnce** (read-write, one client), **ReadOnlyMany** (read-only, many clients), **ReadWriteMany** (read-write, many clients). All Pods sharing a PV must claim the same access mode.

> ⚠️ **Review:** in the source's `pv-nfs` manifest (p. 159), `nfs:` is indented one level deeper than the other `spec` fields. Check it before applying.

---

## 2. Claim the volume and share it between Pods (p. 160–164)
**Prerequisite:** the source's PVC `pv-rwx-500g` (`ReadWriteMany`, request 500Gi, limit 1500Gi, `storageClassName: ""`) and the two StatefulSets `pg` (postgres, `PGDATA=/var/lib/postgresql/data/db-files`) and `box` (busybox, mounting the claim at `/mnt`).

Check the database logs, then list the database files from the box Pod (the `ls` runs **inside the container**):

```bash
kubectl logs db-0
kubectl exec -it box-0 sh
ls /mnt/db-files/
```
**Expected result:** postgres creates a new database in `/var/lib/postgresql/data/db-files`, and the same files (`PG_VERSION`, `base`, `pg_wal`, ...) are visible from `box-0`.

> ⚠️ **Review:** the source refers to the database Pod as `db-0` (inline, p. 164), but the StatefulSet is named `pg`, so its Pod is presumably `pg-0`. In the `box` StatefulSet manifest (p. 164), `volumes:` is also indented under the container. Kept unchanged; check both.

---

## 3. Cleanup: delete the NFS volume (p. 165)
Persistent volumes are expensive. Delete the Filestore instance when you no longer need it.

```bash
gcloud filestore instances delete nfs-server \
   --project=$(gcloud config get-value project) \
   --zone=$(gcloud config get-value compute/zone)
```

---

## 4. Auto-provisioned persistent volumes on GKE (p. 165–168)
Cloud Kubernetes engines usually provide auto-provisioned PVs. On GKE, they are backed by GCE persistent disks.

### 4.1 Create a GKE cluster and get credentials
Creates a one-node zonal cluster `kluster` (version `1.15.12-gke.2`, `g1-small`, COS image, 30 GB standard disk) and writes its credentials to your kubeconfig.

```bash
gcloud beta container clusters create "kluster" \
   --project $(gcloud config get-value project) \
   --zone $(gcloud config get-value compute/zone) \
   --cluster-version "1.15.12-gke.2" \
   --machine-type "g1-small" \
   --image-type "COS" \
   --disk-type "pd-standard" \
   --disk-size "30" \
   --num-nodes "1"
gcloud container clusters get-credentials kluster \
   --zone $(gcloud config get-value compute/zone) \
   --project $(gcloud config get-value project)
```

### 4.2 Create a claim and see the PV created automatically
```bash
kubectl apply -f auto-pvc.yaml
kubectl get pvc
kubectl get pv
```
**Expected result:** the PVC `disk-rwo-10g` is `Bound` with storage class `standard`, and a `pvc-...` PV of 10Gi (reclaim policy `Delete`) has been created for it. You can then use the claim from a Pod (the source's `box` StatefulSet with `claimName: disk-rwo-10g`).

### 4.3 Release the volume and delete the cluster
Deleting the claim releases the PV, which is removed (`Delete` reclaim policy). Then remove the cluster.

```bash
kubectl delete pvc disk-rwo-10g
kubectl get pv
gcloud beta container clusters delete "kluster" \
   --project $(gcloud config get-value project) \
   --zone $(gcloud config get-value compute/zone)
```
**Expected result:** `kubectl get pv` returns `No resources found`.
