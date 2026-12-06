#!/usr/bin/env bash
# Chapter 08 — Application Self-Healing
# kubectl commands from chapter08.md, in the same order (CKA exam practice).
#
# Reference script: run the commands one at a time and read chapter08.md first.
# Only kubectl commands are included. Steps that use gcloud, ssh, openssl, or files on
# the nodes are NOT included; comments point to them where a kubectl command depends on them.

if [[ "${1:-}" != "--run" ]]; then
  echo "Reference script: copy the commands one at a time (see chapter08.md)."
  echo "To run every command in order anyway: bash $0 --run"
  return 0 2>/dev/null || exit 0
fi

# ----- 1. A bare Pod does not survive a node drain -----
kubectl run nginx --image=nginx
kubectl get pods -o wide
kubectl drain worker-0 --force
kubectl get pods
kubectl uncordon worker-0

# ----- 2. Controller to the rescue -----
kubectl create deployment nginx --image=nginx
kubectl get pods -o wide
kubectl drain worker-0
kubectl get pods -o wide

# ----- 3.1 HTTP request probe -----
# Prerequisite: Pod nginx with an httpGet probe on /healthz, port 80. nginx answers 404 on that
# path, so the probe fails.
kubectl describe pod nginx

# ----- 3.2 Command probe -----
# Prerequisite: Pod postgres with an exec probe running psql ... -U unknownUser -c "select 1".
# That user doesn't exist, so the probe fails.
kubectl describe pod postgres

# ----- 3.3 TCP connection probe -----
# Prerequisite: Pod postgres with a tcpSocket probe on port 5433. Postgres listens on 5432, so the
# connection fails.
kubectl describe pod postgres
