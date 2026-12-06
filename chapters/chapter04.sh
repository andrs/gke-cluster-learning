#!/usr/bin/env bash
# Chapter 04 — Kubernetes Resources
# kubectl commands from chapter04.md, in the same order (CKA exam practice).
#
# Reference script: run the commands one at a time and read chapter04.md first.
# Only kubectl commands are included. Steps that use gcloud, ssh, openssl, or files on
# the nodes are NOT included; comments point to them where a kubectl command depends on them.

if [[ "${1:-}" != "--run" ]]; then
  echo "Reference script: copy the commands one at a time (see chapter04.md)."
  echo "To run every command in order anyway: bash $0 --run"
  return 0 2>/dev/null || exit 0
fi

# ----- 1. Namespaces -----
kubectl create namespace my-ns
kubectl config set-context \
   --current --namespace=my-ns

# ----- 2. Labels and selectors -----
kubectl get pods -l app=nginx -A

# ----- 3. Annotations -----
# Prerequisite: a Deployment named nginx exists.
kubectl annotate deployments.apps nginx \
   mytool/mem-size=1G
