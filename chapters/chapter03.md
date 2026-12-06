# Chapter 03 — Accessing the Cluster

The usual way to use `kubectl` is from your development machine instead of from the cluster hosts. This chapter installs kubectl on your machine and configures it to access the cluster installed in Chapter 01.

---

## 1. Install kubectl on your dev machine (p. 15–16)
Pick the instructions for your operating system. All three install kubectl `v1.18.6`.

### 1.1 Linux
```bash
curl -LO https://storage.googleapis.com/kubernetes-release/release/v1.18.6/bin/linux/amd64/kubectl
chmod +x ./kubectl
sudo mv ./kubectl /usr/local/bin/kubectl
# Test it is working correctly
kubectl version --client --short
```

### 1.2 macOS
```bash
curl -LO https://storage.googleapis.com/kubernetes-release/release/v1.18.6/bin/darwin/amd64/kubectl
chmod +x ./kubectl
sudo mv ./kubectl /usr/local/bin/kubectl
# Test it is working correctly
kubectl version --client --short
```

### 1.3 Windows
Download the binary, then move it into a directory in your `PATH` (the source gives this step as a comment only).
```bash
curl -LO https://storage.googleapis.com/kubernetes-release/release/v1.18.6/bin/windows/amd64/kubectl.exe
# Move the binary into your PATH,
kubectl version --client --short
```
**Expected result (all platforms):** `Client Version: v1.18.6`.

---

## 2. Access the cluster from the dev machine (p. 16–18)

### 2.1 Get the kubeconfig and point it at the public IP
Copies the kubeconfig from the controller, then replaces the controller's private IP (`10.240.0.10`) with its public IP so the API server is reachable from your machine.

```bash
gcloud compute scp controller:~/.kube/config kubeconfig
KUBERNETES_PUBLIC_ADDRESS=$(gcloud compute instances describe controller \
  --zone $(gcloud config get-value compute/zone) \
  --format='get(networkInterfaces[0].accessConfigs[0].natIP)')
sed -i "s/10.240.0.10/$KUBERNETES_PUBLIC_ADDRESS/" kubeconfig
```

### 2.2 Option A: no existing kubeconfig
If you don't have a kubeconfig file yet, move this one into place.

```bash
mv -i kubeconfig $HOME/.kube/config
```

### 2.3 Option B: merge with an existing kubeconfig
The file defines a cluster `kubernetes`, a user `kubernetes-admin`, and a context `kubernetes-admin@kubernetes`. Every kubeadm cluster uses these same generic names, so first rename them (to `cka`), then merge the file into `$HOME/.kube/config` and switch to the new context.

```bash
sed -i 's/kubernetes/cka/' kubeconfig
KUBECONFIG=$HOME/.kube/config:kubeconfig \
  kubectl config view --merge --flatten > config \
  && mv config $HOME/.kube/config
kubectl config use-context cka-admin@kubernetes
```
**Expected result:** `Switched to context "cka-admin@kubernetes".`

> ⚠️ **Review:** `sed -i 's/kubernetes/cka/'` has no `g` flag, so it replaces only the first occurrence of `kubernetes` on each line. The source expects the resulting context name `cka-admin@kubernetes`; check the file after running it.
