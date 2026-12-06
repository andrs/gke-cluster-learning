#!/usr/bin/env bash
# Chapter 09 — Scheduling Pods
# kubectl commands from chapter09.md, in the same order (CKA exam practice).
#
# Reference script: run the commands one at a time and read chapter09.md first.
# Only kubectl commands are included. Steps that use gcloud, ssh, openssl, or files on
# the nodes are NOT included; comments point to them where a kubectl command depends on them.
#
# Placeholders (replace them with values from your environment; nothing is guessed here):
#   - worker-0 … worker-3: Example node names (the example assumes four nodes).
#   - scheduler-round-robin-xxxxxxxxxx-yyyyy: Pod name of the custom scheduler.
#   - nginx-xxxxxxxxxx-yyyyy: Pod name of the nginx Deployment.

if [[ "${1:-}" != "--run" ]]; then
  echo "Reference script: copy the commands one at a time (see chapter09.md)."
  echo "To run every command in order anyway: bash $0 --run"
  return 0 2>/dev/null || exit 0
fi

# ----- 1.1 Add labels to nodes -----
# REVIEW: the example sample output after kubectl label node worker-2 compute=gpu reads
# node/worker-1 labeled. This is a mismatch in the example output; the command itself labels
# worker-2.
kubectl label node worker-0 disk=ssd
kubectl label node worker-1 disk=ssd
kubectl label node worker-2 disk=hdd
kubectl label node worker-3 disk=hdd
kubectl label node worker-0 compute=gpu
kubectl label node worker-2 compute=gpu

# ----- 2.1 Find the static Pod directory -----
# Note: runs in the foreground until you press Ctrl-C; use another terminal for the next commands.
kubectl proxy

# ----- 2.2 Create a static Pod -----
# In another terminal (not kubectl): read the kubelet configuration through the proxy at
# http://localhost:8001/api/v1/nodes/worker-0/proxy/configz (chapter09.md, section 2.1).
# Prerequisite (not kubectl): on worker-0, write the static Pod manifest /etc/kubernetes/manifests/nginx.yaml
# (chapter09.md, section 2.2).
kubectl get pods
kubectl delete pod nginx-worker-0
kubectl get pods

# ----- 3. Resource requests -----
kubectl create deployment nginx --image=nginx
kubectl set resources deployment nginx \
  --requests=cpu=0.1,memory=1Gi

# ----- 4.1 Check the custom scheduler -----
# Note: keeps watching until you press Ctrl-C.
kubectl logs scheduler-round-robin-xxxxxxxxxx-yyyyy -f

# ----- 4.2 Check Pod placement and the scheduler events -----
kubectl get pods -o wide
kubectl describe pod nginx-xxxxxxxxxx-yyyyy
kubectl get events | grep Scheduled
