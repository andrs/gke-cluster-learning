#!/usr/bin/env bash
# Chapter 05 — The Workloads
# kubectl commands from chapter05.md, in the same order (CKA exam practice).
#
# Reference script: run the commands one at a time and read chapter05.md first.
# Only kubectl commands are included. Steps that use gcloud, ssh, openssl, or files on
# the nodes are NOT included; comments point to them where a kubectl command depends on them.

if [[ "${1:-}" != "--run" ]]; then
  echo "Reference script: copy the commands one at a time (see chapter05.md)."
  echo "To run every command in order anyway: bash $0 --run"
  return 0 2>/dev/null || exit 0
fi

# ----- 1.1 Imperatively, and generate its YAML template -----
kubectl run nginx --image=nginx
kubectl run nginx --image=nginx --dry-run=client -o yaml

# ----- 1.2 From a simplified template -----
kubectl apply -f simple.yaml

# ----- 2.1 Create the Deployment and check its status and history -----
kubectl create deployment nginx --image=nginx:1.10
kubectl rollout status deployment nginx
kubectl rollout history deployment nginx

# ----- 2.2 Update the image and record the change cause -----
kubectl set image deployment nginx nginx=nginx:1.11
kubectl rollout history deployment nginx
kubectl set image deployment nginx nginx=nginx:1.12 --record
kubectl rollout history deployment nginx

# ----- 2.3 Set the change cause with an annotation -----
kubectl set image deployment nginx nginx=nginx:1.13
kubectl annotate deployment nginx \
  kubernetes.io/change-cause="update to revision 1.13" \
  --record=false --overwrite=true
kubectl rollout history deployment nginx

# ----- 2.4 Edit the Deployment spec -----
# Note: opens the resource in your editor ($EDITOR).
kubectl edit deployment nginx
kubectl describe pod -l app=nginx
kubectl annotate deployment nginx \
  kubernetes.io/change-cause="add FOO environment variable" \
  --record=false --overwrite=true
kubectl rollout history deployment nginx

# ----- 2.5 Roll back -----
# REVIEW: the history output printed in the original example after the undo labels revision 5 as
# add FOO envvar, while the annotation set in 2.4 was add FOO environment variable. This is an
# inconsistency in the example sample output, not in the commands.
kubectl rollout undo deployment nginx
kubectl rollout history deployment nginx
kubectl rollout undo deployment nginx --to-revision=3
kubectl rollout history deployment nginx
kubectl get replicaset

# ----- 3.1 Run one Pod to completion -----
# Prerequisite: the a-job Job from the original example is applied (bash image running sleep 1;
# exit 0, restartPolicy: Never).
kubectl get pods
kubectl get jobs
kubectl get jobs a-job -o yaml

# ----- 3.2 A Job that always fails -----
# Prerequisite: the a-job-failing Job from the original example is applied (exits with status 1,
# backoffLimit: 3).
kubectl get pods
kubectl get jobs a-job-failing -o yaml

# ----- 3.3 Run several Pods until one completes -----
# Note: keeps watching until you press Ctrl-C.
kubectl apply -f job-parallel.yaml && kubectl get pods -w

# ----- 3.4 Run several Pods until several complete -----
# REVIEW: the original example manifests for both job-parallel.yaml variants have indentation
# problems (for example restartPolicy and parallelism misplaced in the first variant, and
# template: spec: on one line in the second). Check the YAML before applying.
# Note: keeps watching until you press Ctrl-C.
kubectl apply -f job-parallel.yaml && kubectl get pods -w
