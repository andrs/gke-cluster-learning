# Chapter 01 — Creating a Cluster with kubeadm

This chapter deploys a single-control-plane Kubernetes cluster on Google Cloud virtual machines: one controller VM and two worker VMs in a dedicated VPC. Docker, kubeadm, kubelet and kubectl are installed on each host, the control plane is initialized with kubeadm, the Calico network add-on is installed, and the workers are joined.

**Placeholders in this chapter**
| Placeholder | Meaning |
|---|---|
| `my-project` | Example project ID; create your own project in the Google Cloud Console first. |
| `<token>` | Bootstrap token printed by `kubeadm init` (or obtained with `kubeadm token list` / `kubeadm token create`). |
| `<hash>` | SHA-256 hash of the cluster CA public key (obtained with the `openssl` pipeline at the end). |

---

## 1. Provision compute resources

### 1.1 Log in and set region, zone, and project (p. 1–2)
Logs in to Google Cloud from a local terminal and sets the default region, zone, and project used by later `gcloud` commands. If you work from Google Cloud Shell, you can skip the login step.
**Prerequisite:** a project (here `my-project`) created from the Google Cloud Console.

```bash
gcloud auth login
gcloud config set compute/region us-west1
gcloud config set compute/zone us-west1-c
gcloud config set project my-project
```
**Expected result:** each `config set` prints `Updated property [...]`.

### 1.2 Create the VPC and subnet (p. 2)
All machines in the cluster need full network connectivity, so a dedicated Virtual Private Cloud (VPC) hosts the cluster, with a subnet that provides the host addresses.

```bash
gcloud compute networks create kubernetes-cluster --subnet-mode custom
gcloud compute networks subnets create kubernetes \
  --network kubernetes-cluster \
  --range 10.240.0.0/24
```
**Expected result:** `Created [...]` for the network `kubernetes-cluster` and the subnet `kubernetes`.

### 1.3 Create firewall rules (p. 2–3)
The first rule allows internal communication (TCP, UDP, ICMP) from the host subnet `10.240.0.0/24` and the Pod network `10.244.0.0/16`. The second rule allows external SSH (22), Kubernetes API (6443), and ICMP traffic from anywhere.

```bash
gcloud compute firewall-rules create \
  kubernetes-cluster-allow-internal \
  --allow tcp,udp,icmp \
  --network kubernetes-cluster \
  --source-ranges 10.240.0.0/24,10.244.0.0/16
gcloud compute firewall-rules create \
  kubernetes-cluster-allow-external \
  --allow tcp:22,tcp:6443,icmp \
  --network kubernetes-cluster \
  --source-ranges 0.0.0.0/0
```

### 1.4 Reserve a public IP and create the controller VM (p. 3)
Reserves a static public IP address for the controller, stores it in `PUBLIC_IP`, and creates the controller VM (Ubuntu 18.04, `n1-standard-1`, 200 GB disk, private IP `10.240.0.10`) attached to that address.

```bash
gcloud compute addresses create kubernetes-controller \
  --region $(gcloud config get-value compute/region)
PUBLIC_IP=$(gcloud compute addresses describe kubernetes-controller \
    --region $(gcloud config get-value compute/region) \
    --format 'value(address)')
gcloud compute instances create controller \
    --async \
    --boot-disk-size 200GB \
    --can-ip-forward \
    --image-family ubuntu-1804-lts \
    --image-project ubuntu-os-cloud \
    --machine-type n1-standard-1 \
    --private-network-ip 10.240.0.10 \
    --scopes compute-rw,storage-ro,service-management,service-control, logging-write, monitoring \
    --subnet kubernetes \
    --address $PUBLIC_IP
```
**Expected result:** `Instance creation in progress for [controller]`.

> ⚠️ **Review:** the `--scopes` list contains spaces after the commas (`service-control, logging-write, monitoring`), exactly as printed in the source. Spaces split the value into separate shell arguments; verify before running.

### 1.5 Create the worker VMs (p. 4)
Creates two worker VMs, `worker-0` and `worker-1`, with private IPs `10.240.0.20` and `10.240.0.21`.

```bash
for i in 0 1; do \
  gcloud compute instances create worker-${i} \
    --async \
    --boot-disk-size 200GB \
    --can-ip-forward \
    --image-family ubuntu-1804-lts \
    --image-project ubuntu-os-cloud \
    --machine-type n1-standard-1 \
    --private-network-ip 10.240.0.2${i} \
    -- scopes compute-rw,storage-ro,service-management,service-control,logging-write, monitoring \
    --subnet kubernetes; \
done
```
**Expected result:** `Instance creation in progress for [worker-0]` and `[worker-1]`.

> ⚠️ **Review:** as printed in the source, this command has `-- scopes` (space after the dashes) and a space in `logging-write, monitoring`. Compare with the controller command in 1.4 before running.

---

## 2. Install Docker on the hosts (p. 4–6)
**Repeat these steps on the controller and on each worker.** The example connects to the controller.

### 2.1 Connect and install prerequisites
```bash
gcloud compute ssh controller
# Install packages to allow apt to use a repository over HTTPS
sudo apt-get update && sudo apt-get install -y \
   apt-transport-https ca-certificates curl software-properties-common
```

### 2.2 Add the Docker repository and install Docker CE
Adds Docker's GPG key and apt repository, lists the available Docker versions, installs a specific version (the example uses `5:19.03.12~3-0`), and holds the packages so they are not upgraded automatically.

```bash
# Add Docker's official GPG key
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo apt-key add -
# Add Docker apt repository
sudo add-apt-repository \
  "deb [arch=amd64] https://download.docker.com/linux/ubuntu \
  $(lsb_release -cs) \
  stable"
# List available versions of Docker
apt-cache madison docker-ce
# Install Docker CE, for example version 5:19.03.12~3-0
sudo apt-get update && sudo apt-get install -y \
  docker-ce=5:19.03.12~3-0~ubuntu-bionic \
  docker-ce-cli=5:19.03.12~3-0~ubuntu-bionic
sudo apt-mark hold containerd.io docker-ce docker-ce-cli
```

### 2.3 Configure the Docker daemon and restart Docker
Writes `/etc/docker/daemon.json` (systemd cgroup driver, json-file logs capped at 100m, overlay2 storage driver), then reloads systemd and restarts and enables Docker.

```bash
# Setup daemon
cat <<EOF | sudo tee /etc/docker/daemon.json
{
  "exec-opts": ["native.cgroupdriver=systemd"],
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "100m"
  },
  "storage-driver": "overlay2"
}
EOF
sudo mkdir -p /etc/systemd/system/docker.service.d
# Restart docker
sudo systemctl daemon-reload
sudo systemctl restart docker
sudo systemctl enable docker
```

---

## 3. Install kubeadm, kubelet, and kubectl on the hosts (p. 6)
**Repeat these steps on the controller and on each worker.** Adds the Kubernetes apt repository, lists the available kubeadm versions, installs version `1.18.6-00` of kubelet, kubeadm and kubectl, and holds them.

```bash
gcloud compute ssh controller
# Add GPG key
curl -s https://packages.cloud.google.com/apt/doc/apt-key.gpg | sudo apt-key add -
# Add Kubernetes apt repository
cat <<EOF | sudo tee /etc/apt/sources.list.d/kubernetes.list
deb https://apt.kubernetes.io/ kubernetes-xenial main
EOF
# Get Kubernetes apt repository data
sudo apt-get update
# List available versions of kubeadm
apt-cache madison kubeadm
# Install selected version (here 1.18.6-00)
sudo apt-get install -y kubelet=1.18.6-00 kubeadm=1.18.6-00 kubectl=1.18.6-00
sudo apt-mark hold kubelet kubeadm kubectl
```

---

## 4. Initialize the control plane node (p. 7–8)
**Run these steps on the controller only.**

### 4.1 Run kubeadm init
Gets the controller's public IP into `KUBERNETES_PUBLIC_ADDRESS`, then initializes the cluster with the Pod network CIDR `10.244.0.0/16`, ignores the CPU-count preflight check, and adds the public IP to the API server certificate. Initialization takes several minutes.

```bash
gcloud config set compute/zone us-west1-c # or your selected zone
KUBERNETES_PUBLIC_ADDRESS=$(gcloud compute instances describe controller \
  --zone $(gcloud config get-value compute/zone) \
  --format='get(networkInterfaces[0].accessConfigs[0].natIP)')
sudo kubeadm init \
  --pod-network-cidr=10.244.0.0/16 \
  --ignore-preflight-errors=NumCPU \
  --apiserver-cert-extra-sans=$KUBERNETES_PUBLIC_ADDRESS
```
**Expected result:** at the end, kubeadm prints a `kubeadm join ...` command. **Copy it**; you need it to join the workers.

### 4.2 Save the admin kubeconfig
Copies the kubeconfig generated by the installation into your home directory, which gives you admin access to the cluster.

```bash
mkdir -p $HOME/.kube
sudo cp -i /etc/kubernetes/admin.conf $HOME/.kube/config
sudo chown $(id -u):$(id -g) $HOME/.kube/config
kubectl get nodes
```
**Expected result:** the controller node is listed as `NotReady` (no Pod network yet).

### 4.3 Install the Calico Pod network add-on
```bash
kubectl apply -f https://docs.projectcalico.org/manifests/calico.yaml
kubectl get pods -A
kubectl get nodes
```
**Expected result:** wait until all Pods are `Running`; the controller node then becomes `Ready`.

---

## 5. Join the workers (p. 8–9)
**Repeat on each worker.** Run the join command saved from `kubeadm init`.

```bash
sudo kubeadm join 10.240.0.10:6443 --token <token> \
  --discovery-token-ca-cert-hash sha256:<hash>
```

### 5.1 Recover the token and hash (on the controller)
If you did not save the join command, list the existing tokens. Tokens expire after 24 hours; if yours has expired, create a new one. Then compute the CA certificate hash.

```bash
kubeadm token list
kubeadm token create
openssl x509 -pubkey -in /etc/kubernetes/pki/ca.crt | \
   openssl rsa -pubin -outform der 2>/dev/null | \
   openssl dgst -sha256 -hex | sed 's/^.* //'
```
**Expected result:** `kubeadm token create` prints a new token, and the `openssl` pipeline prints the hex hash to use as `<hash>`.
