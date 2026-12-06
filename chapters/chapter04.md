# Chapter 04 — Kubernetes Resources

Kubernetes works declaratively: you create resources through the Kubernetes API, they are stored in etcd, and controllers make sure the infrastructure matches what you declared. Most resources have three parts:
- **metadata**: name, namespace, labels, annotations, and so on;
- **spec**: the specification you give the cluster, which controllers read to know what to do;
- **status**: the current state of the resource as observed by controllers.

---

## 1. Namespaces (p. 20)
Some resources (namespaced resources) belong to a namespace: a logical separation in which resource names must be unique. RBAC authorization also uses namespaces.

Create a namespace, then make it the default namespace of the current kubeconfig context. Otherwise, pass `--namespace` to each command, or `--all-namespaces` (`-A`) to work across all namespaces.

```bash
kubectl create namespace my-ns
kubectl config set-context \
   --current --namespace=my-ns
```
**Expected result:** `namespace/my-ns created`, then `Context "..." modified.`

---

## 2. Labels and selectors (p. 20–22)
Labels are key-value pairs you can attach to any resource. Kubernetes components and tools use them to select resources by attribute instead of by name: Services and Deployments select their Pods with label selectors, and Pods can target nodes by label (see Chapter 09).

Many kubectl commands accept `--selector` (`-l`). This one lists, in all namespaces, the Pods labeled `app=nginx`:

```bash
kubectl get pods -l app=nginx -A
```

---

## 3. Annotations (p. 22)
Annotations are metadata attached to a resource, generally meant for tools and Kubernetes extensions rather than the spec. This command adds the annotation `mytool/mem-size=1G` to the `nginx` Deployment imperatively. The same annotation can be set declaratively under `metadata.annotations` in the manifest.

**Prerequisite:** a Deployment named `nginx` exists.

```bash
kubectl annotate deployments.apps nginx \
   mytool/mem-size=1G
```
**Expected result:** `deployment.apps/nginx annotated`.
