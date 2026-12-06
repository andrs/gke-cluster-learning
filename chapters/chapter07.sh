#!/usr/bin/env bash
# Chapter 07 — Scaling an Application
# kubectl commands from chapter07.md, in the same order (CKA exam practice).
#
# Reference script: run the commands one at a time and read chapter07.md first.
# Only kubectl commands are included. Steps that use gcloud, ssh, openssl, or files on
# the nodes are NOT included; comments point to them where a kubectl command depends on them.
#
# Placeholders (replace them with values from your environment; nothing is guessed here):
#   nginx-xxxxxxxxxx-yyyyy is the name of the Pod created by the nginx Deployment (from kubectl get
#   pods).

if [[ "${1:-}" != "--run" ]]; then
  echo "Reference script: copy the commands one at a time (see chapter07.md)."
  echo "To run every command in order anyway: bash $0 --run"
  return 0 2>/dev/null || exit 0
fi

# ----- 1. Manual scaling -----
kubectl create deployment nginx --image=nginx
kubectl scale deployment nginx --replicas=4

# ----- 2.1 Install and configure the Metrics Server -----
# REVIEW: the edit snippet in the original example prints the last flag as - --
# kubelet-preferred-address-types=InternalIP (space after --), while the installation text gives
# --kubelet-preferred-address-types=InternalIP. Use the form without the space, and verify.
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.3.7/components.yaml
# Note: opens the resource in your editor ($EDITOR).
kubectl edit deployment metrics-server -n kube-system
kubectl get apiservice v1beta1.metrics.k8s.io -o yaml
kubectl top nodes

# ----- 2.2 Create a Deployment with a CPU request and an HPA -----
kubectl create deployment nginx --image=nginx
kubectl set resources --requests=cpu=0.05 deployment/nginx
kubectl autoscale deployment nginx \
--min=1 --max=4 --cpu-percent=5

# ----- 2.3 Generate load and watch the HPA scale up -----
kubectl get pods
# Note: runs in the foreground until you press Ctrl-C; use another terminal for the next commands.
kubectl port-forward pod/nginx-xxxxxxxxxx-yyyyy 8084:80
# In another terminal (not kubectl): generate load with the curl loop on http://localhost:8084
# (chapter07.md, section 2.3).
kubectl top pods
kubectl get hpa nginx
kubectl get pods

# ----- 2.4 Watch the HPA scale down -----
# Stop the curl loop first; the HPA scales back down about 5 minutes later.
# Note: keeps watching until you press Ctrl-C.
kubectl get hpa nginx -w
kubectl describe hpa nginx
