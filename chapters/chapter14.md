# Chapter 14 — Observability

Kubernetes has many moving parts, so you need tools to understand what is happening, or what happened, between them. This chapter covers debugging, logging, and monitoring.

**Placeholder:** `nginx-d9bc977d8-h66wf` is a Pod name from the source's example run. Replace it with a Pod name from `kubectl get pods`.

---

## 1. Debugging at the Kubernetes level (p. 175–177)
Managed resources have a `spec` and a `status`: controllers act on the spec and report in the status. `kubectl describe` shows a resource's metadata, its spec and status in readable form, and the **events** attached to it. Events often reveal the root cause: a Pod that can't be scheduled, an image that can't be pulled, a missing volume, ConfigMap or Secret, or a failing probe.

```bash
kubectl describe pods nginx-d9bc977d8-h66wf
```
**Expected result:** the Pod details, ending with events such as `Scheduled`, `Pulling`, `Pulled`, `Created`, `Started`.

To see all events in the cluster, use `kubectl get events`; add `-w` to keep waiting for new events (stop with Ctrl-C):
```bash
kubectl get events
kubectl get events -w
```

---

## 2. Debugging inside containers (p. 178)
`kubectl exec` runs a command in a container (the container must include the tool you want to run). For interactive commands, add `--stdin --tty` (`-it`). The last two commands run **inside the container's shell**.

```bash
kubectl exec nginx-d9bc977d8-h66wf -- ls /usr/share/nginx/html
kubectl exec -it nginx-d9bc977d8-h66wf -- bash
ls /usr/share/nginx/html
exit
```
**Expected result:** `index.html`.

---

## 3. Debugging Services (p. 178–180)
Runs two nginx replicas behind a Service, then checks that the Service has two backends and that their IPs match the Pods' IPs.

```bash
kubectl create deployment nginx --image=nginx
kubectl scale deployment/nginx --replicas=2
kubectl expose deployment nginx --port=80
kubectl get endpoints nginx
kubectl describe service nginx
kubectl get pods -l app=nginx -o wide
```
**Expected result:** the Endpoints and `describe` output list two `IP:80` addresses, and `-o wide` shows the same IPs for the two Pods.

---

## 4. Logging (p. 180–182)
Containers must write logs to stdout or stderr for Kubernetes to make them available. `kubectl logs` shows the logs of one Pod, or of a set of Pods selected by label. `--prefix` adds the Pod and container name to each line.

```bash
kubectl logs nginx
kubectl logs -l app=nginx --prefix
```
Other flags: `--follow`/`-f` (stream), `--previous`/`-p` (logs of the previous, crashed container), `--container`/`-c` or `--all-containers`, and `--timestamps`.

Without shell commands, the source also notes:
- With kubeadm, node-level logs are in `/var/log/pods`, and log rotation is up to the cluster administrator.
- A node logging agent such as fluentd, run as a DaemonSet, can ship logs to an external backend.
- An application that only writes log files can use a sidecar that streams those files to stdout.

---

## 5. Monitoring (p. 182–183)
`kubectl top` shows CPU and memory usage for nodes and Pods.
**Prerequisite:** the Metrics Server, installed as in Chapter 07.

```bash
kubectl top nodes
kubectl top pods
```
The Metrics Server only provides a limited set of short-term metrics. The source recommends a complete monitoring solution such as **Prometheus** (server, client libraries, node exporter, alert manager) with **Grafana** dashboards.
