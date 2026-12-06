#!/usr/bin/env bash
# Chapter 02 — Control Plane Components
# kubectl commands from chapter02.md, in the same order (CKA exam practice).
#
# Reference script: run the commands one at a time and read chapter02.md first.
# Only kubectl commands are included. Steps that use gcloud, ssh, openssl, or files on
# the nodes are NOT included; comments point to them where a kubectl command depends on them.

if [[ "${1:-}" != "--run" ]]; then
  echo "Reference script: copy the commands one at a time (see chapter02.md)."
  echo "To run every command in order anyway: bash $0 --run"
  return 0 2>/dev/null || exit 0
fi

# ----- 1.2 Control plane Pods in kube-system -----
kubectl get pods -n kube-system
kubectl describe pods -n kube-system etcd-controller
kubectl logs -n kube-system etcd-controller
