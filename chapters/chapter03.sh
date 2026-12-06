#!/usr/bin/env bash
# Chapter 03 — Accessing the Cluster
# kubectl commands from chapter03.md, in the same order (CKA exam practice).
#
# Reference script: run the commands one at a time and read chapter03.md first.
# Only kubectl commands are included. Steps that use gcloud, ssh, openssl, or files on
# the nodes are NOT included; comments point to them where a kubectl command depends on them.

if [[ "${1:-}" != "--run" ]]; then
  echo "Reference script: copy the commands one at a time (see chapter03.md)."
  echo "To run every command in order anyway: bash $0 --run"
  return 0 2>/dev/null || exit 0
fi

# ----- 1.1 Linux -----
# Test it is working correctly
kubectl version --client

# ----- 1.2 macOS -----
# Test it is working correctly
kubectl version --client

# ----- 1.3 Windows -----
# Move the binary into your PATH,
kubectl version --client

# ----- 2.3 Option B: merge with an existing kubeconfig -----
# REVIEW: sed -i 's/kubernetes/cka/' has no g flag, so it replaces only the first occurrence of
# kubernetes on each line. The original example expects the resulting context name
# cka-admin@kubernetes; check the file after running it.
# Prerequisite (not kubectl): copy the controller kubeconfig to ./kubeconfig, replace the private IP, and rename
# 'kubernetes' to 'cka' in it (chapter03.md, sections 2.1 and 2.3).
# This command merges ./kubeconfig into $HOME/.kube/config.
KUBECONFIG=$HOME/.kube/config:kubeconfig \
  kubectl config view --merge --flatten > config \
  && mv config $HOME/.kube/config
kubectl config use-context cka-admin@kubernetes
