# Chapter 16 — Command-Line Tools

This chapter is a reference for **kubectl** (by command family), **Helm** (package manager), and **Kustomize** (manifest customization).

Many kubectl entries in the source are only command **names** followed by a description, with no arguments. They are listed as printed. Most need arguments, such as a resource type or name, to do something useful.

**Placeholders in this chapter**
| Placeholder | Meaning |
|---|---|
| `podname`, `imagename` | Pod name and container image. |
| `type/name`, `local-port`, `remote-port` | Target (Pod, workload, or Service) and ports for port-forward. |
| `my-svc`, `pinghost`, `myhost`, `an-svc.domain.com` | Example names from the source. |
| `my-wp-install`, `my-nginx`, `test-my-nginx` | Example Helm release and chart names. |

---

## 1. kubectl

### 1.1 Shell completion (p. 193)
`kubectl completion` prints shell code that enables auto-completion. Source its output to turn completion on for the current shell (bash or zsh). `--help` explains how to install it permanently.

```bash
kubectl completion
source <(kubectl completion bash)
source <(kubectl completion zsh)
kubectl completion --help
```

### 1.2 Managing the kubeconfig file (p. 194–195)
kubectl reads credentials from `$HOME/.kube/config` by default. Use the `--kubeconfig` flag or the `KUBECONFIG` variable (a colon-separated list of files, merged in memory) to read other files. `kubectl config` has subcommands to edit clusters (`get-clusters`, `set-cluster`, `delete-cluster`), users (`set-credentials`), and contexts (`get-contexts`, `set-context`, `delete-context`, `rename-context`). It also has `set`/`unset` for any field, `current-context`, `use-context`, and `view` (with `--minify` for the current context only).

```bash
kubectl config
```

### 1.3 Generic commands (p. 195–196)
- `apply` applies YAML/JSON templates (declarative mode).
- `get` lists resources (`-o yaml` for full definitions).
- `delete` removes resources.
- `edit` edits a resource in your `EDITOR`.
- `create namespace` creates a namespace.

```bash
kubectl apply
kubectl get
kubectl delete
kubectl edit
kubectl create namespace
```

### 1.4 Creating and parameterizing workloads (p. 196–198)
`kubectl run` deploys a workload. Most of its forms are deprecated; the remaining one runs a single-container Pod. `kubectl create deployment` creates a Deployment in its simplest form; adjust it afterwards with the `set` and `scale` commands. For both, add `--dry-run=client -o yaml` to print the manifest instead of creating it.

```bash
kubectl run
kubectl run podname --image=imagename
kubectl create deployment
kubectl create deployment nginx --image=nginx
```

`kubectl create cronjob` creates a CronJob from an image and a schedule, optionally with a command after `--` (useful with generic images like busybox). `man 5 crontab` documents the schedule format. `kubectl create job` runs a Job, either from an image and command or from an existing CronJob (ignoring its schedule).

```bash
kubectl create cronjob
kubectl create cronjob pinghost --image=busybox \
--schedule="10 * * * *" \
-- sh -c 'ping -c 1 myhost'
man 5 crontab
kubectl create job
kubectl create job pinghost --image=busybox \
-- sh -c 'ping -c 1 myhost'
kubectl create job pinghost --from=cronjob/pinghost
```

- `scale` sets the replica count of a Deployment, ReplicaSet or StatefulSet, selected by type/name, label selector or file.
- `autoscale` creates an auto-scaler with the `min`, `max` and `cpu-percent` flags.
- `rollout` handles rolling updates and rollbacks (see Chapter 05).

```bash
kubectl scale
kubectl autoscale
kubectl rollout
```

### 1.5 Configuring workloads (p. 198–199)
`kubectl create configmap` takes key/value pairs from env-style files (`--from-env-file`), files or directories (`--from-file`), or literals (`--from-literal`). `kubectl create secret` has three forms:
- `generic`, which works like `configmap`;
- `docker-registry`, from `--from-file` or from `--docker-server` / `--docker-username` / `--docker-password` / `--docker-email` (see Chapter 11);
- `tls`, from `--cert` and `--key`.

```bash
kubectl create configmap
kubectl create secret
```

### 1.6 Exposing Pods (p. 200–201)
`kubectl create service` has one form per Service type:
- `clusterip` takes ports with `--tcp` and adds the selector `app=my-svc`, which you will probably need to edit. Use `--clusterip=x.y.z.a` for a fixed IP or `--clusterip=None` for a headless Service.
- `nodeport` also accepts `--node-port`.
- `loadbalancer` cannot set the underlying node port.
- `externalname` points to an external DNS name.

`kubectl expose` creates a Service for an existing Service, Pod, ReplicaSet or Deployment.

```bash
kubectl create service
kubectl create service clusterip my-svc \
--tcp=8084:80
kubectl create service nodeport my-svc \
--tcp=8084:80 --node-port=30080
kubectl create service loadbalancer my-svc \
--tcp=8084:80
kubectl create service externalname my-svc \
--external-name=an-svc.domain.com
kubectl expose
```

### 1.7 Authorization, annotations, and labels (p. 201)
These commands create and check authorizations (see Chapter 11). `annotate` attaches tool-oriented metadata; `label` edits the labels used as selectors.

```bash
kubectl create role
kubectl create clusterrole
kubectl create rolebinding
kubectl create clusterrolebinding
kubectl create serviceaccount
kubectl auth
kubectl annotate
kubectl label
```

### 1.8 Interacting with the application (p. 202–203)
- `attach` attaches to a running process.
- `exec` runs a new command in a container.
- `cp` copies files between your computer and a container, using the paths `/path/to/file`, `pod:/path/to/file` or `namespace/pod:/path/to/file`, with `-c` to choose the container.
- `describe` shows a resource's details.
- `logs` prints a container's logs.
- `port-forward` forwards local ports to a Pod, a workload managing a Pod, or a Service. `--address` sets the local listen address (default `127.0.0.1`).
- `proxy` runs a local proxy to the API server.
- `top` shows resource usage.

```bash
kubectl attach
kubectl exec
kubectl cp
kubectl describe
kubectl logs
kubectl port-forward
kubectl port-forward type/name local-port:remote-port
kubectl proxy
kubectl top
```

### 1.9 Managing clusters (p. 203–204)
- `taint` edits node taints.
- `uncordon` / `cordon` mark a node schedulable or unschedulable.
- `drain` cordons a node and evicts its Pods.
- `certificate` approves or denies CSRs.
- `cluster-info` shows the master and service addresses; its `dump` subcommand dumps debugging information.
- `version` shows the client and server versions.

```bash
kubectl taint
kubectl uncordon
kubectl cordon
kubectl drain
kubectl certificate
kubectl cluster-info
kubectl version
```

### 1.10 Getting documentation (p. 204)
- `api-versions` lists the API versions the server supports.
- `api-resources` lists the API resources the server supports.
- `explain` documents a resource's fields.
- `options` lists the generic flags.
- `help` shows inline help.

```bash
kubectl api-versions
kubectl api-resources
kubectl explain
kubectl options
kubectl help
```

---

## 2. Helm (p. 204–209)
Helm is a package manager for Kubernetes. Charts (packages) are stored in repositories, and the `helm` command searches, installs, upgrades, rolls back and uninstalls them.

### 2.1 Install Helm v3.3.0 (p. 205–206)
Linux:
```bash
curl -LO https://get.helm.sh/helm-v3.3.0-linux-amd64.tar.gz
tar zxvf helm-v3.3.0-linux-amd64.tar.gz
sudo mv ./linux-amd64/helm /usr/local/bin/helm
# Test it is working correctly
helm version --short
```
macOS:
```bash
curl -LO https://get.helm.sh/helm-v3.3.0-darwin-amd64.tar.gz
tar zxvf helm-v3.3.0-linux-amd64.tar.gz
sudo mv ./linux-amd64/helm /usr/local/bin/helm
# Test it is working correctly
helm version --short
```
> ⚠️ **Review:** the macOS instructions download the `darwin-amd64` archive but then extract `helm-v3.3.0-linux-amd64.tar.gz` and move `./linux-amd64/helm`. Kept exactly as in the source.

Windows (unzip the file and move `helm` into your `PATH`; the source gives these steps as comments only):
```bash
url -LO https://get.helm.sh/helm-v3.3.0-windows-amd64.zip
# Unzip the downloaded file,
# Move the helm binary into your PATH,
helm version --short
```
> 🚩 **Flagged for review:** the download command starts with `url` instead of `curl`. Kept exactly as in the source.

**Expected result (all platforms):** `v3.3.0+g8a4aeec`.

### 2.2 Add a repository and install a chart (p. 206)
A fresh Helm install has no repositories. Add the Bitnami repository and install the WordPress chart as the release `my-wp-install`.

```bash
helm repo list
helm repo add bitnami https://charts.bitnami.com/bitnami
helm repo list
helm install my-wp-install bitnami/wordpress
```
**Expected result:** the first `helm repo list` shows `Error: no repositories to show`; the second lists `bitnami`.

### 2.3 Upgrade, history, rollback, uninstall (p. 207–208)
```bash
helm upgrade my-wp-install bitnami/wordpress
helm history my-wp-install
helm rollback my-wp-install 1
helm history my-wp-install
helm uninstall my-wp-install
```
**Expected result:** after the rollback, the history shows a new revision 3, `Rollback to 1`.

### 2.4 Create, package, and install your own chart (p. 208–209)
`helm create` generates a chart skeleton:
- `Chart.yaml` holds the metadata.
- `templates/` holds Go-templated manifests for a Deployment, Service, Ingress, ServiceAccount and HPA.
- `values.yaml` holds the values that fill in the templates.

Edit or replace these files, then package the chart and install the archive locally (or publish it to a Helm repository).

```bash
helm create my-nginx
tree my-nginx
helm package my-nginx/
helm install test-my-nginx ./my-nginx-0.1.0.tgz
```
**Expected result:** `Successfully packaged chart and saved it to: my-nginx-0.1.0.tgz`.

---

## 3. Kustomize (p. 209–217)
Kustomize customizes manifests instead of templating them. It is useful for deploying an application to a limited number of environments. You write **base** manifests, then **overlays** that apply patches and modifiers per environment.

### 3.1 Base and overlays (p. 210–214)
**Prerequisite:** the file tree shown in the source: `base/` (`deployment.yaml`, `service.yaml`, `kustomization.yaml`), plus `dev/` and `production/` overlays (`kustomization.yaml`, `namespace.yaml`, `resources-patch.yaml`).

`tree .` shows the layout. `kubectl apply -k` reads the `kustomization.yaml` in the given directory, loads its resources, applies its patches and modifiers, then applies the result. `kubectl delete -k` removes the same resources.

```bash
tree .
cd base
kubectl apply -k .
# clean
kubectl delete -k .
```
**Expected result:** `service/nginx created`, `deployment.apps/nginx created`.

The `dev` overlay (no commands in the source) uses `bases` to build on `../base/`, adds a namespace resource, and applies modifiers (`namespace: dev`, `commonLabels: env: dev`) and a `patchesStrategicMerge` patch that adds resource requests. Other modifiers: `namePrefix`/`nameSuffix`, `commonAnnotations`, `images`, `replicas`.

> ⚠️ **Review:** the source's `dev/namespace.yaml` (p. 213) has no `apiVersion` field. Check it before applying.

### 3.2 Rolling configuration update with `configMapGenerator` (p. 214–217)
**Prerequisite:** the source's `deployment.yaml` (nginx serving `/usr/share/nginx/html` from the ConfigMap `static-files`), `index.html` (`version 1`), and a `kustomization.yaml` with a `configMapGenerator` for `static-files`.

The generator adds a hash suffix to the ConfigMap name and updates the reference in the Deployment. Changing the file content therefore creates a new ConfigMap and triggers a rolling update of the Deployment.

```bash
kubectl apply -k .
kubectl get deployments.apps nginx -o jsonpath='{.spec.template.spec.volumes[0].configMap.name}'
echo 'version 2' > index.html
kubectl apply -k .
kubectl get deployments.apps nginx -o jsonpath='{.spec.template.spec.volumes[0].configMap.name}'
kubectl rollout history deployment nginx
```
**Expected result:** the first apply creates `static-files-<hash>` and the Deployment references it. After the edit, a new `static-files-<newhash>` is created, the Deployment is reconfigured, and the rollout history shows revision 2.

Set `options.disableNameSuffixHash: true` in the generator to turn this behavior off.
