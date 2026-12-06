# ☸️ gke-cluster-learning

Hands-on examples for preparing the **CKA (Certified Kubernetes Administrator)** exam, organized as **16 chapter files**. Each chapter groups the commands for one topic, with a short explanation, the prerequisites, and the expected result for each step. The material starts with building a cluster from scratch with `kubeadm` on Google Cloud VMs and goes on to workloads, networking, security, storage, observability, upgrades, and command-line tools.

---

## 📑 Table of Contents

- [🎯 Learning Goals](#-learning-goals)
- [📚 Chapters](#-chapters)
- [🧰 Prerequisites](#-prerequisites)
- [🧭 How to Use the Chapters](#-how-to-use-the-chapters)
- [🧪 Run Commands in a Test Environment](#-run-commands-in-a-test-environment)
- [📁 Other Files in This Repository](#-other-files-in-this-repository)

---

## 🎯 Learning Goals

By working through the chapters, you will practice how to:

- 🏗️ **Build a cluster**: provision a VPC, firewall rules and VMs on Google Cloud, then install a cluster with `kubeadm` (1 controller, 2 workers, Calico networking).
- 🔍 **Understand the control plane**: inspect `kubelet`, `etcd`, the API server, the scheduler, and Static Pods.
- 🔑 **Access the cluster** from your own machine with `kubectl` and kubeconfig contexts.
- 📦 **Run and manage workloads**: Pods, Deployments, rollouts and rollbacks, Jobs and CronJobs.
- ⚙️ **Configure applications** with environment variables, ConfigMaps, Secrets, and the downward API.
- 📈 **Scale and self-heal**: manual scaling, the HorizontalPodAutoscaler, node drains, and liveness probes.
- 🗓️ **Control scheduling** with node labels, Static Pods, resource requests, and a custom scheduler.
- 🌐 **Expose applications** with Services, Endpoints, and an nginx Ingress controller (including TLS).
- 🔐 **Secure the cluster**: certificate, basic-auth, token and service-account authentication; RBAC; security contexts; network policies; private registries.
- 💾 **Use persistent storage** with NFS (Filestore) and auto-provisioned volumes on GKE.
- 🩺 **Observe and debug** with events, `kubectl exec`, logs, and `kubectl top`.
- 🔄 **Upgrade and back up** a cluster: kubeadm upgrades, node maintenance, and etcd backup and restore.
- 🛠️ **Use the tooling**: the `kubectl` command families, Helm charts, and Kustomize overlays.

---

## 📚 Chapters

| # | 📖 Guide | 🧪 kubectl Script | Topics |
|---|---|---|---|
| 01 | [Creating a Cluster with kubeadm](chapters/chapter01.md) | [`chapter01.sh`](chapters/chapter01.sh) | VPC, firewall, VMs, Docker, kubeadm init/join, Calico |
| 02 | [Control Plane Components](chapters/chapter02.md) | [`chapter02.sh`](chapters/chapter02.sh) | kubelet, `kube-system` Pods, Static Pod manifests |
| 03 | [Accessing the Cluster](chapters/chapter03.md) | [`chapter03.sh`](chapters/chapter03.sh) | Install kubectl, copy and merge the kubeconfig, switch context |
| 04 | [Kubernetes Resources](chapters/chapter04.md) | [`chapter04.sh`](chapters/chapter04.sh) | Namespaces, labels and selectors, annotations |
| 05 | [The Workloads](chapters/chapter05.md) | [`chapter05.sh`](chapters/chapter05.sh) | Pods, Deployments, update and rollback, Jobs, CronJob schedules |
| 06 | [Configuring Applications](chapters/chapter06.md) | [`chapter06.sh`](chapters/chapter06.sh) | Env vars, ConfigMaps, Secrets, downward API, projected volumes |
| 07 | [Scaling an Application](chapters/chapter07.md) | [`chapter07.sh`](chapters/chapter07.sh) | `kubectl scale`, Metrics Server, HorizontalPodAutoscaler |
| 08 | [Application Self-Healing](chapters/chapter08.md) | [`chapter08.sh`](chapters/chapter08.sh) | Node drain, controllers, liveness probes, QoS classes |
| 09 | [Scheduling Pods](chapters/chapter09.md) | [`chapter09.sh`](chapters/chapter09.sh) | Node labels and selectors, Static Pods, resource requests, multiple schedulers |
| 10 | [Discovery and Load Balancing](chapters/chapter10.md) | [`chapter10.sh`](chapters/chapter10.sh) | Services, Endpoints, Service types, Ingress, HTTPS |
| 11 | [Security](chapters/chapter11.md) | [`chapter11.sh`](chapters/chapter11.sh) | Authentication, RBAC, security contexts, network policies, private registries |
| 12 | [Persistent Volumes](chapters/chapter12.md) | [`chapter12.sh`](chapters/chapter12.sh) | NFS PV with Filestore, PVCs, auto-provisioned volumes on GKE |
| 13 | [Multi-container Pod Design Patterns](chapters/chapter13.md) | [`chapter13.sh`](chapters/chapter13.sh) | Init, sidecar, adapter, and ambassador containers *(concepts only, no commands)* |
| 14 | [Observability](chapters/chapter14.md) | [`chapter14.sh`](chapters/chapter14.sh) | Events, debugging in containers and Services, logging, monitoring |
| 15 | [Upgrading the Cluster](chapters/chapter15.md) | [`chapter15.sh`](chapters/chapter15.sh) | kubeadm upgrade of the controller and workers, OS maintenance, etcd backup and restore, GKE upgrades |
| 16 | [Command-Line Tools](chapters/chapter16.md) | [`chapter16.sh`](chapters/chapter16.sh) | kubectl reference, Helm, Kustomize |

---

## 🧰 Prerequisites

These are the requirements that come up in the chapters themselves:

- ☁️ **A Google Cloud project with billing enabled**, and the **`gcloud` CLI**. The cluster in Chapter 01 runs on Compute Engine VMs. Later chapters also use firewall rules (Ch. 10), Filestore (Ch. 12), and a GKE cluster (Ch. 12). You can also work from **Google Cloud Shell**.
- 💻 **A terminal with common tools**: `curl`, `openssl` (Ch. 01, 10, 11), `sed`, `envsubst` (Ch. 11), `python` for `json.tool` (Ch. 09), and `tree` (Ch. 16).
- ☸️ **`kubectl`**: installed on the cluster hosts in Chapter 01, and on your dev machine in Chapter 03 (Linux, macOS, or Windows).
- ⛵ **Helm v3**: installation steps are in Chapter 16.
- 🐳 **A container registry account** (optional): only needed for the private-registry exercises in Chapter 11.
- 🧠 **Basic Linux and shell skills**: SSH to VMs (`gcloud compute ssh`), `apt`, `systemctl`, and editing files.

> ℹ️ The chapters use these versions: Kubernetes **1.37** (latest release, installed from `pkgs.k8s.io` in Ch. 01; the Ch. 15 upgrade examples still target **1.18 → 1.19**), with **kubectl v1.36.6** on the dev machine (Ch. 03), Ubuntu **18.04** hosts, Docker CE **19.03**, Metrics Server **v0.3.7**, ingress-nginx **v0.34.1**, and Helm **v3.3.0**. Some of these versions and APIs (for example `extensions/v1beta1` Ingress) are outdated, so expect differences on current clusters.

---

## 🧭 How to Use the Chapters

1. 🚀 **Start with Chapter 01.** It builds the cluster (`controller`, `worker-0`, `worker-1`) that most later chapters use.
2. 📖 **Read each section from top to bottom.** Every topic has:
   - an explanation of what the commands do,
   - the **prerequisites** (for example, "apply the manifest first" or "repeat on each worker"),
   - the commands in a `bash` code block,
   - the **expected result**.
3. 🔁 **Keep the order within a section.** Many sections depend on variables or resources created earlier, such as `KUBERNETES_PUBLIC_ADDRESS`, `CLUSTER_NAME`, `HTTP_PORT` and `WORKER_IP`.
4. 🏷️ **Replace the placeholders.** Each chapter has a placeholder table at the top: values like `<token>`, `<hash>`, `nginx-xxxxxxxxxx-yyyyy` and `$NODENAME` must be replaced with values from your own environment. Pod names, for example, come from `kubectl get pods`.
5. 📄 **Write the manifests the chapters refer to.** Some steps assume a YAML manifest (for example `simple.yaml`, `job-parallel.yaml`, `box.yaml`, `auto-pvc.yaml`). The chapters describe what each one must contain.
6. ⚠️ **Read the review notes.** Notes marked ⚠️ / 🚩 point out commands or manifests that look incomplete or inconsistent. Commands are kept **exactly as in the original examples**, so check these before running them.
7. 🧪 **Use the `.sh` scripts as a kubectl checklist.** Each `chapters/chapterNN.sh` lists only the `kubectl` commands from its chapter, in the same order. `gcloud`, `ssh` and other steps are left out, and comments point to them where a `kubectl` command depends on them. `# REVIEW:` comments repeat the ⚠️ / 🚩 notes. By default a script only prints a reminder. `bash chapters/chapterNN.sh --run` runs every command in order, but copying them one at a time is safer.
8. 🧹 **Clean up** when a chapter tells you to (for example, deleting the Filestore instance and the GKE cluster in Chapter 12).

---

## 🧪 Run Commands in a Test Environment

> [!WARNING]
> Run these commands **only in a dedicated test or learning environment**, never on a production cluster or project.

Many exercises change things that affect a whole cluster or create billable resources:
- 🔥 They open firewall rules to `0.0.0.0/0`.
- 🔥 They drain nodes and edit API server manifests.
- 🔥 They restore etcd.
- 🔥 They create users and RBAC bindings.
- 💸 They create cloud resources that cost money (VMs, Filestore, GKE clusters).

Remember to delete cloud resources when you are done.

---

## 📁 Other Files in This Repository

| File | Description |
|---|---|
| [`all-commands.md`](all-commands.md) | All the CKA example commands in one file, grouped by chapter and topic. |
| [`commands.md`](commands.md) | A runbook that maps the Chapter 01–04 workflow onto a **GKE Standard** cluster (private nodes, Workload Identity, Dataplane V2, Shielded Nodes). |
| [`gke-installation.sh`](gke-installation.sh) | A script that creates a GKE Standard cluster, `andres-gke`, in `europe-southwest1`. It sets up the VPC, subnet, Cloud NAT, a node service account, and the cluster, then deploys the Chapter 04 example resources. Run `./gke-installation.sh cleanup` to remove everything. |
| [`kubeconfig.sh`](kubeconfig.sh) | A script that configures `kubectl` access to `andres-gke` (credentials, context rename, default namespace). The `--add-my-ip` option adds your IP to the cluster's authorized networks. |

> 💡 The scripts read the project ID from your active `gcloud` configuration (`gcloud config get-value project`) and create billable resources. Review the variables at the top of each script before running it.

---

Happy learning! ☸️🚀
