#!/usr/bin/env bash
# Chapter 06 — Configuring Applications
# kubectl commands from chapter06.md, in the same order (CKA exam practice).
#
# Reference script: run the commands one at a time and read chapter06.md first.
# Only kubectl commands are included. Steps that use gcloud, ssh, openssl, or files on
# the nodes are NOT included; comments point to them where a kubectl command depends on them.
#
# Placeholders (replace them with values from your environment; nothing is guessed here):
#   - nginx-xxxxxxxxxx-yyyyy: Name of a Pod created by the nginx Deployment. Get the real name with
#     kubectl get pods.
#   - nginx-85d7c97f64-9knh9, nginx-7d797b5788-xzw79: Pod names from the example runs. Replace them
#     with your own Pod name.

if [[ "${1:-}" != "--run" ]]; then
  echo "Reference script: copy the commands one at a time (see chapter06.md)."
  echo "To run every command in order anyway: bash $0 --run"
  return 0 2>/dev/null || exit 0
fi

# ----- 1. Environment variables: declared directly -----
kubectl run nginx --image=nginx \
  --env VAR1=value1 \
  --env VAR2=value2
kubectl create deployment nginx --image=nginx
kubectl set env deployment nginx \
  --env VAR1=value1 \
  --env VAR2=value2

# ----- 2. Environment variables: specific keys from a ConfigMap or Secret -----
kubectl create configmap vars \
  --from-literal=var1=value1 \
  --from-literal=var2=value2 \
  --from-literal=var3=value3
kubectl create secret generic passwords \
  --from-literal=pass1=foo \
  --from-literal=pass2=bar
kubectl create deployment nginx --image=nginx
kubectl set env deployment nginx \
  --from=configmap/vars \
  --keys="var1,var2"
kubectl set env deployment nginx \
  --from=secret/passwords \
  --keys="pass1"

# ----- 3. Environment variables: all keys from a ConfigMap or Secret -----
kubectl create configmap vars \
  --from-literal=var1=value1 \
  --from-literal=var2=value2
kubectl create secret generic passwords \
  --from-literal=pass1=foo
kubectl create deployment nginx --image=nginx
kubectl set env deployment nginx \
  --from=configmap/vars
kubectl set env deployment nginx \
  --from=secret/passwords

# ----- 4. Environment variables from Pod fields -----
# Prerequisite: the example Deployment that maps Pod fields (metadata.name, metadata.namespace,
# metadata.uid, spec.nodeName, spec.serviceAccountName, status.hostIP, status.podIP) to POD_*
# variables through fieldRef. This command prints those variables from inside the container.
kubectl exec -it nginx-xxxxxxxxxx-yyyyy bash -- -c "env | grep POD_"

# ----- 5. Configuration file from a ConfigMap -----
# REVIEW: the Deployment manifest the original example uses to mount this ConfigMap has template:
# nested under selector: and configMap: config instead of configMap: { name: config }. Check it
# before applying.
# Prerequisite (not kubectl): create ./nginx.conf with the heredoc shown in chapter06.md, section 5.
kubectl create configmap config --from-file=nginx.conf

# ----- 6. Configuration file from a Secret -----
# REVIEW: in the example mounting manifest, containers: is indented under the secret: volume.
# Check it before applying.
kubectl create secret generic passwords \
  --from-literal=password=foobar

# ----- 7.1 Pod fields (downwardAPI volume at /pod) -----
# Prerequisite: the example Deployment mounting metadata.name, namespace, uid, labels, annotations
# under /pod/metadata.
kubectl exec nginx-xxxxxxxxxx-yyyyy bash -- -c \
  'for i in /pod/metadata/*; do echo $i; cat -n $i; echo ; done'

# ----- 7.2 Container resource fields (downwardAPI volume at /resources) -----
# Prerequisite: the example Deployment with CPU/memory requests and limits mounted under
# /resources.
kubectl exec nginx-85d7c97f64-9knh9 bash -- -c \
  'for i in /resources/*/*; do echo $i; cat -n $i; echo ; done'

# ----- 7.3 Mixed sources (projected volume at /config) -----
# Prerequisite: the example ConfigMap values and Deployment with a projected volume mixing
# ConfigMap keys and resource fields in the same directory.
kubectl exec nginx-7d797b5788-xzw79 bash -- -c \
  'for i in /config/*/*; do echo $i; cat -n $i; echo ; done'
