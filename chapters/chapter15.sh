#!/usr/bin/env bash
# Chapter 15 — Upgrading the Cluster
# kubectl commands from chapter15.md, in the same order (CKA exam practice).
#
# Reference script: run the commands one at a time and read chapter15.md first.
# Only kubectl commands are included. Steps that use gcloud, ssh, openssl, or files on
# the nodes are NOT included; comments point to them where a kubectl command depends on them.
#
# Placeholders (replace them with values from your environment; nothing is guessed here):
#   $NODENAME is the name of the node you are maintaining.
#
# Sections 1-5 are for the kubeadm cluster from Chapter 01 (nodes "controller", "worker-0").
# On the GKE cluster from gke-installation.sh there is no "controller" node: use section 6 below.

if [[ "${1:-}" != "--run" ]]; then
  echo "Reference script: copy the commands one at a time (see chapter15.md)."
  echo "To run every command in order anyway: bash $0 --run"
  return 0 2>/dev/null || exit 0
fi

# ----- 1.2 Drain the controller and check the upgrade plans -----
# Prerequisite (not kubectl): kubeadm 1.19.0-00 installed on the controller (chapter15.md, 1.1).
kubectl drain controller --ignore-daemonsets \
   --delete-local-data

# ----- 1.3 Apply the upgrade and make the node schedulable again -----
# Prerequisite (not kubectl): on the controller: sudo kubeadm upgrade plan, then sudo kubeadm upgrade apply v1.19.0.
kubectl uncordon controller

# ----- 1.4 Upgrade kubelet and kubectl on the controller -----
# Prerequisite (not kubectl): kubelet and kubectl 1.19.0-00 installed on the controller (1.4).
kubectl get nodes

# ----- 2. Upgrade the workers -----
kubectl drain worker-0 --ignore-daemonsets
# Prerequisite (not kubectl): on worker-0: install kubeadm 1.19.0-00, run sudo kubeadm upgrade node, and upgrade
# kubelet and kubectl (chapter15.md, section 2). Repeat drain/upgrade/uncordon for each worker.
kubectl uncordon worker-0
kubectl get nodes

# ----- 3. Upgrade the operating system -----
kubectl drain $NODENAME --ignore-daemonsets
# Do the OS or hardware maintenance on the node here, then:
kubectl uncordon $NODENAME

# ----- 4. Back up a cluster -----
# REVIEW: the certificate flags look swapped: --cacert points to server.crt, while --cert points
# to ca.crt and --key to ca.key. Kept exactly as in the original example; verify the paths before
# relying on this backup.
kubectl exec -it -n kube-system etcd-controller \
   sh -- -c "ETCDCTL_API=3 etcdctl snapshot save snapshot.db \
   --cacert /etc/kubernetes/pki/etcd/server.crt \
   --cert /etc/kubernetes/pki/etcd/ca.crt \
   --key /etc/kubernetes/pki/etcd/ca.key"
# Copies the snapshot from the etcd Pod to the current directory.
kubectl cp -n kube-system etcd-controller:snapshot.db snapshot.db

# ----- 6. Upgrading a GKE cluster (andres-gke) -----
# Prerequisite (not kubectl): control plane and node pool upgraded with
# gcloud container clusters upgrade (chapter15.md, 6.2 and 6.3).
kubectl get nodes

# ----- 6.4 Node maintenance on GKE -----
# NODENAME must be a GKE node name from `kubectl get nodes`. SSH goes through IAP (chapter15.md, 6.4).
kubectl drain $NODENAME --ignore-daemonsets --delete-emptydir-data
kubectl uncordon $NODENAME
