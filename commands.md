# GKE Standard Cluster `andres-gke` — Command Runbook

Based on the CKA exam-preparation kubeadm lab in Chapters 01–04 of this repository (`chapters/`).
That lab builds a **kubeadm** cluster on Compute Engine VMs: 1 controller VM, 2 worker VMs, Docker, Calico.
This runbook does the same job on **GKE Standard**. Google manages the control plane, so the Docker, kubeadm, and Calico steps are not needed.

| Item | Value |
|---|---|
| Mode | GKE Standard, zonal |
| Region / Zone | `europe-southwest1` (Madrid) / `europe-southwest1-a` |
| Cluster | `andres-gke` |
| Nodes | 2 × `e2-standard-2` (the kubeadm lab's `worker-0` and `worker-1`) |
| Networking | VPC-native, private nodes, Dataplane V2 (replaces Calico) |
| Security | Workload Identity Federation, Shielded Nodes, least-privilege node SA, authorized networks on the control plane endpoint |

---

## 0. Variables

```bash
export PROJECT_ID="<PROJECT_ID>"            # e.g. my-project
export REGION="europe-southwest1"           # Madrid
export ZONE="europe-southwest1-a"
export CLUSTER_NAME="andres-gke"
export NETWORK="${CLUSTER_NAME}-vpc"
export SUBNET="${CLUSTER_NAME}-subnet"
export NODE_SA_NAME="${CLUSTER_NAME}-nodes"
export NODE_SA="${NODE_SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"
export MY_IP="$(curl -s https://ifconfig.me)"   # your workstation's public IP, used for API access
```

**IAM roles the operator needs** (or `roles/owner` in a sandbox project):
`roles/container.admin`, `roles/compute.networkAdmin`, `roles/compute.securityAdmin`,
`roles/iam.serviceAccountAdmin`, `roles/iam.serviceAccountUser`, `roles/resourcemanager.projectIamAdmin`,
`roles/serviceusage.serviceUsageAdmin`, `roles/iap.tunnelResourceAccessor` (for SSH to nodes).

---

## 1. Authenticate and configure gcloud  *(Ch. 1 – Provisioning)*

```bash
gcloud auth login
gcloud config set project "${PROJECT_ID}"
gcloud config set compute/region "${REGION}"
gcloud config set compute/zone "${ZONE}"

gcloud services enable \
  container.googleapis.com \
  compute.googleapis.com \
  iam.googleapis.com \
  iap.googleapis.com
```

- Log in as a user (`gcloud auth login`). Do not activate a downloaded service-account JSON key.
- Enabling the APIs takes about 1 minute. `container.googleapis.com` also enables Compute Engine as a dependency.

**Verify**
```bash
gcloud config list
gcloud services list --enabled --filter="name:(container.googleapis.com compute.googleapis.com)"
```

---

## 2. Network: VPC, subnet, firewall, Cloud NAT  *(Ch. 1 – VPC, subnet, firewall rules)*

### 2.1 Dedicated VPC (custom subnet mode)
```bash
gcloud compute networks create "${NETWORK}" \
  --subnet-mode=custom
```

### 2.2 Subnet with secondary ranges (VPC-native / IP aliasing)
```bash
gcloud compute networks subnets create "${SUBNET}" \
  --network="${NETWORK}" \
  --region="${REGION}" \
  --range=10.240.0.0/24 \
  --secondary-range=pods=10.244.0.0/16,services=10.96.0.0/20 \
  --enable-private-ip-google-access
```
- `10.240.0.0/24`: node IPs, as in the kubeadm lab.
- `pods=10.244.0.0/16`: the pod CIDR the kubeadm lab passes to `kubeadm init --pod-network-cidr`.
- `services=10.96.0.0/20`: ClusterIP range (4,096 Services).
- `--enable-private-ip-google-access`: private nodes can reach Google APIs, such as Artifact Registry and Cloud Logging, without public IPs.

### 2.3 Firewall: SSH to nodes through IAP only
GKE creates the internal node, pod, and control-plane rules itself, so the kubeadm lab's `allow-internal` rule is not needed.
The kubeadm lab's `allow-external` rule (`tcp:22,tcp:6443` from `0.0.0.0/0`) is replaced by two narrower controls: IAP-only SSH below, and **authorized networks** on the API endpoint (step 4).
```bash
gcloud compute firewall-rules create "${CLUSTER_NAME}-allow-iap-ssh" \
  --network="${NETWORK}" \
  --direction=INGRESS \
  --action=ALLOW \
  --rules=tcp:22 \
  --source-ranges=35.235.240.0/20
```
- `35.235.240.0/20` is Google's IAP TCP-forwarding range. Port 22 is never exposed to the internet.

### 2.4 Cloud Router + Cloud NAT (egress for private nodes)
This replaces the kubeadm lab's public IPs on the VMs. Private nodes need NAT to pull public images such as `nginx` from Docker Hub.
```bash
gcloud compute routers create "${CLUSTER_NAME}-router" \
  --network="${NETWORK}" \
  --region="${REGION}"

gcloud compute routers nats create "${CLUSTER_NAME}-nat" \
  --router="${CLUSTER_NAME}-router" \
  --region="${REGION}" \
  --auto-allocate-nat-external-ips \
  --nat-all-subnet-ip-ranges \
  --enable-logging
```

**Verify**
```bash
gcloud compute networks subnets describe "${SUBNET}" --region="${REGION}" \
  --format="yaml(ipCidrRange,secondaryIpRanges,privateIpGoogleAccess)"
gcloud compute firewall-rules list --filter="network:${NETWORK}"
gcloud compute routers nats describe "${CLUSTER_NAME}-nat" \
  --router="${CLUSTER_NAME}-router" --region="${REGION}"
```

---

## 3. Least-privilege node service account  *(replaces the kubeadm lab's `--scopes compute-rw,...`)*

```bash
gcloud iam service-accounts create "${NODE_SA_NAME}" \
  --display-name="GKE ${CLUSTER_NAME} node SA"

# Minimum permissions for nodes: logging, monitoring, metadata
gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
  --member="serviceAccount:${NODE_SA}" \
  --role="roles/container.defaultNodeServiceAccount"

# Pull images from Artifact Registry in this project
gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
  --member="serviceAccount:${NODE_SA}" \
  --role="roles/artifactregistry.reader"
```
- Without `--service-account`, nodes run as the Compute Engine default SA, which often holds `roles/editor`. Use the dedicated SA so nodes get only what they need.
- Pods should **not** use the node SA. Give them their own identities through Workload Identity Federation (enabled in step 4).

**Verify**
```bash
gcloud projects get-iam-policy "${PROJECT_ID}" \
  --flatten="bindings[].members" \
  --filter="bindings.members:serviceAccount:${NODE_SA}" \
  --format="table(bindings.role)"
```

---

## 4. Create the GKE Standard cluster  *(replaces controller and worker VMs, Docker, kubeadm init/join, Calico)*

```bash
gcloud container clusters create "${CLUSTER_NAME}" \
  --zone="${ZONE}" \
  --release-channel=regular \
  --num-nodes=2 \
  --machine-type=e2-standard-2 \
  --image-type=COS_CONTAINERD \
  --disk-type=pd-balanced \
  --disk-size=100 \
  --network="${NETWORK}" \
  --subnetwork="${SUBNET}" \
  --enable-ip-alias \
  --cluster-secondary-range-name=pods \
  --services-secondary-range-name=services \
  --enable-private-nodes \
  --master-ipv4-cidr=172.16.0.0/28 \
  --enable-master-authorized-networks \
  --master-authorized-networks="${MY_IP}/32" \
  --enable-dataplane-v2 \
  --workload-pool="${PROJECT_ID}.svc.id.goog" \
  --workload-metadata=GKE_METADATA \
  --service-account="${NODE_SA}" \
  --enable-shielded-nodes \
  --shielded-secure-boot \
  --shielded-integrity-monitoring \
  --enable-autoupgrade \
  --enable-autorepair \
  --logging=SYSTEM,WORKLOAD \
  --monitoring=SYSTEM
```

| Flag | Why |
|---|---|
| `--release-channel=regular` | Google picks and upgrades the version. The kubeadm lab pinned `1.18.6-00`, which is long past end of life. |
| `--num-nodes=2` | Number of nodes **per zone**. With a single zone this matches the kubeadm lab's 2 workers. |
| `--machine-type=e2-standard-2` | The kubeadm lab's `n1-standard-1` (1 vCPU) is too small for GKE system pods. The kubeadm lab even needed `--ignore-preflight-errors=NumCPU`. |
| `--image-type=COS_CONTAINERD` | Container-Optimized OS with containerd. This replaces Ubuntu 18.04 + Docker. |
| `--enable-ip-alias` + secondary range names | VPC-native cluster. Pod IPs come from `10.244.0.0/16`. |
| `--enable-private-nodes` / `--master-ipv4-cidr` | Nodes get no public IPs. The `/28` holds the control-plane peering range. |
| `--enable-master-authorized-networks` | Only `${MY_IP}` can reach the public API endpoint. This replaces the kubeadm lab's `tcp:6443` open to `0.0.0.0/0`. |
| `--enable-dataplane-v2` | eBPF networking (Cilium) with NetworkPolicy enforcement. This replaces the kubeadm lab's `kubectl apply -f calico.yaml`. |
| `--workload-pool` / `--workload-metadata=GKE_METADATA` | Workload Identity Federation: Kubernetes SAs map to IAM, and the node metadata server is concealed from pods. |
| `--shielded-*` | Secure Boot and integrity monitoring on the nodes. |

Creation takes about 5–8 minutes. GKE creates and joins the nodes itself, so there is no `kubeadm join`, token, or CA hash step.

**Verify**
```bash
gcloud container clusters describe "${CLUSTER_NAME}" --zone="${ZONE}" \
  --format="yaml(status,currentMasterVersion,currentNodeVersion,releaseChannel,privateClusterConfig.enablePrivateNodes,networkConfig.datapathProvider,workloadIdentityConfig,shieldedNodes)"
gcloud container node-pools list --cluster="${CLUSTER_NAME}" --zone="${ZONE}"
```

---

## 5. Access the cluster from your dev machine  *(Ch. 3 – Accessing the Cluster)*

### 5.1 Install kubectl and the GKE auth plugin
```bash
# gcloud installed via apt (Debian/Ubuntu), as on this host (/usr/bin/gcloud):
sudo apt-get update
sudo apt-get install -y kubectl google-cloud-cli-gke-gcloud-auth-plugin

# OR, if gcloud was installed from the standalone SDK archive:
gcloud components install kubectl gke-gcloud-auth-plugin
```
- `gke-gcloud-auth-plugin` is **required**. kubectl uses it to get short-lived OAuth tokens. Without it you get `no Auth Provider found` or `executable gke-gcloud-auth-plugin not found`.

**Verify**
```bash
kubectl version --client
gke-gcloud-auth-plugin --version
```

### 5.2 Get the kubeconfig
This one command replaces the kubeadm lab's `gcloud compute scp controller:~/.kube/config`, the `sed` of the IP address, and the `KUBECONFIG=... kubectl config view --merge --flatten` merge.
```bash
gcloud container clusters get-credentials "${CLUSTER_NAME}" \
  --zone="${ZONE}" \
  --project="${PROJECT_ID}"
```
- It writes or merges a context named `gke_${PROJECT_ID}_${ZONE}_${CLUSTER_NAME}` into `~/.kube/config`. No admin client certificate is stored on disk.

### 5.3 Rename and switch the context  *(kubeadm lab: `sed -i 's/kubernetes/cka/'` + `use-context`)*
```bash
kubectl config get-contexts
kubectl config rename-context "gke_${PROJECT_ID}_${ZONE}_${CLUSTER_NAME}" "${CLUSTER_NAME}"
kubectl config use-context "${CLUSTER_NAME}"
```

**Verify**
```bash
kubectl config current-context
kubectl config view --minify
kubectl get nodes -o wide
kubectl get pods -A
```
All nodes should be `Ready` with no `EXTERNAL-IP`, and all pods should be `Running`.

---

## 6. Explore the cluster components  *(Ch. 2 – Control Plane Components)*

On GKE, Google runs the control plane (kube-apiserver, etcd, kube-scheduler, kube-controller-manager). It is **not** visible as pods and you cannot SSH to it. Node components can still be inspected.

### 6.1 Control plane (managed)
```bash
kubectl cluster-info
gcloud container clusters describe "${CLUSTER_NAME}" --zone="${ZONE}" \
  --format="yaml(endpoint,currentMasterVersion,privateClusterConfig)"
kubectl get --raw='/readyz?verbose'
```

### 6.2 System pods in `kube-system`
```bash
kubectl get pods -n kube-system
# With Dataplane V2 there is no kube-proxy. anetd (Cilium) handles Services and NetworkPolicy.
ANETD_POD=$(kubectl get pods -n kube-system -l k8s-app=cilium -o jsonpath='{.items[0].metadata.name}')
kubectl describe pods -n kube-system "${ANETD_POD}"
kubectl logs -n kube-system "${ANETD_POD}" --tail=50
```

### 6.3 kubelet on a node (systemd), over IAP SSH
```bash
NODE=$(kubectl get nodes -o jsonpath='{.items[0].metadata.name}')
gcloud compute ssh "${NODE}" --zone="${ZONE}" --tunnel-through-iap

# on the node:
sudo systemctl status kubelet
sudo journalctl -u kubelet --no-pager | tail -50
exit
```
- The kubeadm lab's `ls /etc/kubernetes/manifests/` has no GKE equivalent, because the control-plane static pods are not on your nodes.

---

## 7. Kubernetes resources  *(Ch. 4 – Kubernetes Resources)*

### 7.1 Namespaces
```bash
kubectl create namespace my-ns
kubectl config set-context --current --namespace=my-ns
```
**Verify**
```bash
kubectl get namespaces
kubectl config view --minify --output 'jsonpath={..namespace}'; echo
```

### 7.2 Labels and selectors: Deployment + Service
```bash
cat <<'EOF' | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: nginx
spec:
  replicas: 2
  selector:
    # the pods managed by the Deployment are the ones with this label
    matchLabels:
      app: nginx
  template:
    metadata:
      # pods created by the Deployment will have this label
      labels:
        app: nginx
    spec:
      containers:
      - name: nginx
        image: nginx
        ports:
        - containerPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: nginx
spec:
  selector:
    # distribute traffic to all pods with this label
    app: nginx
  ports:
  - port: 80
    targetPort: 80
EOF
```
**Verify**
```bash
kubectl get pods -l app=nginx -A
kubectl get pods --show-labels
kubectl get svc nginx
kubectl get endpointslices -l kubernetes.io/service-name=nginx
kubectl port-forward svc/nginx 8080:80 &   # then: curl -s localhost:8080 | head -5 ; kill %1
```

### 7.3 Annotations
Imperative:
```bash
kubectl annotate deployments.apps nginx mytool/mem-size=1G
```
Declarative (same result, kept in the manifest):
```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: nginx
  annotations:
    mytool/mem-size: 1G
# [...]
```
**Verify**
```bash
kubectl get deployment nginx -o jsonpath='{.metadata.annotations}'; echo
```

---

## 8. Cleanup  *(delete in reverse order to stop billing)*

```bash
kubectl delete namespace my-ns
gcloud container clusters delete "${CLUSTER_NAME}" --zone="${ZONE}" --quiet
gcloud compute routers nats delete "${CLUSTER_NAME}-nat" --router="${CLUSTER_NAME}-router" --region="${REGION}" --quiet
gcloud compute routers delete "${CLUSTER_NAME}-router" --region="${REGION}" --quiet
gcloud compute firewall-rules delete "${CLUSTER_NAME}-allow-iap-ssh" --quiet
gcloud compute networks subnets delete "${SUBNET}" --region="${REGION}" --quiet
gcloud compute networks delete "${NETWORK}" --quiet
for ROLE in roles/container.defaultNodeServiceAccount roles/artifactregistry.reader; do
  gcloud projects remove-iam-policy-binding "${PROJECT_ID}" \
    --member="serviceAccount:${NODE_SA}" --role="${ROLE}" --quiet
done
gcloud iam service-accounts delete "${NODE_SA}" --quiet
```
**Verify**
```bash
gcloud container clusters list
gcloud compute networks list --filter="name=${NETWORK}"
```

---

## 9. Gotchas, cost, and security notes

- **Cost:** a zonal cluster's management fee ($0.10/h) is covered by the GKE free-tier credit for **one** zonal or Autopilot cluster per billing account. You still pay for the 2 × `e2-standard-2` nodes, the disks, Cloud NAT (hourly fee plus data processed), and logging ingestion. Run step 8 when you are done.
- **Zonal vs. regional:** zonal means a single control-plane replica, which is unavailable during control-plane upgrades. For production, use `--region="${REGION}"` instead of `--zone`. `--num-nodes` then applies **per zone**, so 2 becomes 6 nodes across 3 zones.
- **Authorized networks:** if your public IP changes (VPN, home ISP), kubectl times out. Update it with:
  `gcloud container clusters update "${CLUSTER_NAME}" --zone="${ZONE}" --enable-master-authorized-networks --master-authorized-networks="$(curl -s https://ifconfig.me)/32"`
- **Private nodes without NAT:** image pulls from Docker Hub fail with `ImagePullBackOff`. Step 2.4 is required unless every image comes from Artifact Registry.
- **Quota:** `europe-southwest1` is a newer region. Check that `CPUS` and `IN_USE_ADDRESSES` quotas cover 4 vCPUs plus the NAT IPs: `gcloud compute regions describe "${REGION}" --format="table(quotas.metric,quotas.limit,quotas.usage)"`.
- **IP ranges:** the secondary ranges cannot be changed after the cluster is created. `10.244.0.0/16` allows about 256 nodes with the default 110 pods per node (/24 per node).
- **Autopilot (not used here):** no SSH to nodes, no node pools or machine types to manage, and Dataplane V2, Workload Identity, and Shielded Nodes are always on. Sections 6.3 and 3 would not apply.
- **Credentials hygiene:** a service-account JSON key (`hackathonmarch18th-*.json`) sits in `/home/ubuntu/src`. Do **not** use it for this runbook. Use `gcloud auth login` for humans and Workload Identity Federation for workloads. Delete or rotate that key if it is no longer needed: `gcloud iam service-accounts keys list --iam-account=<SA_EMAIL>`, then `gcloud iam service-accounts keys delete <KEY_ID> --iam-account=<SA_EMAIL>`.
- **kubeadm lab steps intentionally omitted** (managed by GKE): static IP for the controller, VM creation, Docker install, kubeadm/kubelet/kubectl apt install on hosts, `kubeadm init`, the `admin.conf` copy, Calico, `kubeadm join`/`token list`/`token create`, the `openssl` CA hash, and `ls /etc/kubernetes/manifests/`.
