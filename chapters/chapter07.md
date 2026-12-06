# Chapter 07 — Scaling an Application

ReplicaSet and Deployment specs have a `replicas` field: the number of Pod replicas that should run. You can change it manually or let a HorizontalPodAutoscaler (HPA) change it based on CPU usage.

**Placeholder:** `nginx-xxxxxxxxxx-yyyyy` is the name of the Pod created by the `nginx` Deployment (from `kubectl get pods`).

---

## 1. Manual scaling (p. 74)
Declaratively, you edit `spec.replicas` in the Deployment. Imperatively, `kubectl scale` sets it.

```bash
kubectl create deployment nginx --image=nginx
kubectl scale deployment nginx --replicas=4
```
**Expected result:** `deployment.apps/nginx scaled`.

---

## 2. Auto-scaling (p. 74–78)
An HPA scales a Deployment based on the CPU usage of its current replicas. It needs the **Kubernetes Metrics Server** installed in the cluster.

### 2.1 Install and configure the Metrics Server
Installs Metrics Server v0.3.7. Then edit its Deployment: add `hostNetwork: true` to the Pod spec and the flags `--kubelet-insecure-tls` and `--kubelet-preferred-address-types=InternalIP` to the container. Next, check that the `v1beta1.metrics.k8s.io` APIService is available, and confirm that metrics are reported.

```bash
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.3.7/components.yaml
kubectl edit deployment metrics-server -n kube-system
kubectl get apiservice v1beta1.metrics.k8s.io -o yaml
kubectl top nodes
```
**Expected result:** the APIService status shows `all checks passed` / `Available: True`; `kubectl top nodes` lists CPU and memory usage per node.

> ⚠️ **Review:** the edit snippet in the source (p. 75) prints the last flag as `- -- kubelet-preferred-address-types=InternalIP` (space after `--`), while the text on p. 74 gives `--kubelet-preferred-address-types=InternalIP`. Use the form without the space, and verify.

### 2.2 Create a Deployment with a CPU request and an HPA
HPA only works if the Pods have a CPU **request**. This sets a request of `0.05` CPU, then creates an HPA that scales between 1 and 4 replicas with a 5% CPU target. The declarative equivalent is an `autoscaling/v1` HorizontalPodAutoscaler manifest.

```bash
kubectl create deployment nginx --image=nginx
kubectl set resources --requests=cpu=0.05 deployment/nginx
kubectl autoscale deployment nginx \
--min=1 --max=4 --cpu-percent=5
```
**Expected result:** `horizontalpodautoscaler.autoscaling/nginx autoscaled`.

### 2.3 Generate load and watch the HPA scale up
Forward local port 8084 to the Pod:
```bash
kubectl get pods
kubectl port-forward pod/nginx-xxxxxxxxxx-yyyyy 8084:80
```
In **another terminal**, send requests in a loop to raise the CPU usage:
```bash
while : ; do curl http://localhost:8084; done
```
Follow the Pod's CPU usage and the HPA:
```bash
kubectl top pods
kubectl get hpa nginx
kubectl get pods
```
**Expected result:** once CPU usage goes above 5% (for example `7%/5%`), the HPA raises the replica count and a second Pod appears.

### 2.4 Watch the HPA scale down
Stop the `curl` loop. About 5 minutes after CPU usage drops, the replica count goes back to 1. `describe` shows the `SuccessfulRescale` events.

```bash
kubectl get hpa nginx -w
kubectl describe hpa nginx
```
