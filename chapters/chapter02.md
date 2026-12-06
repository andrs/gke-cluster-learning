# Chapter 02 — Control Plane Components

The Kubernetes control plane is made of:
- the API server **kube-apiserver**, the front end of the control plane;
- the key-value store **etcd**, the backing store of all cluster data;
- the scheduler **kube-scheduler**, which selects nodes for new Pods;
- the **kube-controller-manager**, which embeds all the controllers (Node, Replication, Endpoints, Service Account and Token controllers).

Each node runs **kubelet**, which makes sure the Pods assigned to the node run correctly, and **kube-proxy**, which maintains the network rules that Services need.

**Prerequisite:** the cluster built in Chapter 01 (controller node named `controller`).

---

## 1. Explore the control plane services (p. 12)

### 1.1 kubelet (systemd service)
kubelet runs as a Unix service, so its status and logs are available through the usual systemd tools. Run these on a node.

```bash
systemctl status kubelet
journalctl -u kubelet
```

### 1.2 Control plane Pods in `kube-system`
The other components run inside the cluster, in the `kube-system` namespace. Use `kubectl describe` for their status and `kubectl logs` for their logs.

```bash
kubectl get pods -n kube-system
kubectl describe pods -n kube-system etcd-controller
kubectl logs -n kube-system etcd-controller
```
**Expected result:** the list includes `etcd-controller`, `kube-apiserver-controller`, `kube-controller-manager-controller`, `kube-scheduler-controller`, and one `kube-proxy-*` Pod per node.

---

## 2. Static Pod manifests (p. 13)
The control plane runs inside Kubernetes thanks to **Static Pods**: Pod definitions handed directly to a kubelet service. Their manifests are in a directory on the controller.

```bash
gcloud compute ssh controller
ls /etc/kubernetes/manifests/
```
**Expected result:** `etcd.yaml`, `kube-apiserver.yaml`, `kube-controller-manager.yaml`, `kube-scheduler.yaml`.
