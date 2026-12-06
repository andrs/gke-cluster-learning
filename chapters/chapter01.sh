#!/usr/bin/env bash
# Chapter 01 — Creating a Cluster with kubeadm
# kubectl commands from chapter01.md, in the same order (CKA exam practice).
#
# Reference script: run the commands one at a time and read chapter01.md first.
# Only kubectl commands are included. Steps that use gcloud, ssh, openssl, or files on
# the nodes are NOT included; comments point to them where a kubectl command depends on them.
#
# Placeholders (replace them with values from your environment; nothing is guessed here):
#   - my-project: Example project ID; create your own project in the Google Cloud Console first.
#   - <token>: Bootstrap token printed by kubeadm init (or obtained with kubeadm token list / kubeadm
#     token create).
#   - <hash>: SHA-256 hash of the cluster CA public key (obtained with the openssl pipeline at the
#     end).

if [[ "${1:-}" != "--run" ]]; then
  echo "Reference script: copy the commands one at a time (see chapter01.md)."
  echo "To run every command in order anyway: bash $0 --run"
  return 0 2>/dev/null || exit 0
fi

# ----- 4.2 Save the admin kubeconfig -----
# Prerequisite (not kubectl): on the controller, after `kubeadm init`, copy /etc/kubernetes/admin.conf
# to $HOME/.kube/config (chapter01.md, section 4.2).
kubectl get nodes

# ----- 4.3 Install the Calico Pod network add-on -----
kubectl apply -f https://docs.projectcalico.org/manifests/calico.yaml
kubectl get pods -A
kubectl get nodes
