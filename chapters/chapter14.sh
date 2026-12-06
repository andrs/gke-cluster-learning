#!/usr/bin/env bash
# Chapter 14 — Observability
# kubectl commands from chapter14.md, in the same order (CKA exam practice).
#
# Reference script: run the commands one at a time and read chapter14.md first.
# Only kubectl commands are included. Steps that use gcloud, ssh, openssl, or files on
# the nodes are NOT included; comments point to them where a kubectl command depends on them.
#
# Placeholders (replace them with values from your environment; nothing is guessed here):
#   nginx-d9bc977d8-h66wf is an example Pod name. Replace it with a Pod name from kubectl get pods.

if [[ "${1:-}" != "--run" ]]; then
  echo "Reference script: copy the commands one at a time (see chapter14.md)."
  echo "To run every command in order anyway: bash $0 --run"
  return 0 2>/dev/null || exit 0
fi

# ----- 1. Debugging at the Kubernetes level -----
kubectl describe pods nginx-d9bc977d8-h66wf
kubectl get events
# Note: keeps watching until you press Ctrl-C.
kubectl get events -w

# ----- 2. Debugging inside containers -----
kubectl exec nginx-d9bc977d8-h66wf -- ls /usr/share/nginx/html
# Inside the container, list /usr/share/nginx/html, then exit (chapter14.md, section 2).
# Note: opens an interactive shell in the container; type exit to come back.
kubectl exec -it nginx-d9bc977d8-h66wf -- bash

# ----- 3. Debugging Services -----
kubectl create deployment nginx --image=nginx
kubectl scale deployment/nginx --replicas=2
kubectl expose deployment nginx --port=80
kubectl get endpoints nginx
kubectl describe service nginx
kubectl get pods -l app=nginx -o wide

# ----- 4. Logging -----
kubectl logs nginx
kubectl logs -l app=nginx --prefix

# ----- 5. Monitoring -----
# Prerequisite: the Metrics Server, installed as in Chapter 07.
kubectl top nodes
kubectl top pods
