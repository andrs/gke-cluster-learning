#!/usr/bin/env bash
# Chapter 16 — Command-Line Tools
# kubectl commands from chapter16.md, in the same order (CKA exam practice).
#
# Reference script: run the commands one at a time and read chapter16.md first.
# Only kubectl commands are included. Steps that use gcloud, ssh, openssl, or files on
# the nodes are NOT included; comments point to them where a kubectl command depends on them.
#
# Many kubectl entries in chapter16.md are bare command names from its reference list.
# They need arguments; run as is, most of them print help or an error.
#
# Placeholders (replace them with values from your environment; nothing is guessed here):
#   - podname, imagename: Pod name and container image.
#   - type/name, local-port, remote-port: Target (Pod, workload, or Service) and ports for
#     port-forward.
#   - my-svc, pinghost, myhost, an-svc.domain.com: Example names from the original example.
#   - my-wp-install, my-nginx, test-my-nginx: Example Helm release and chart names.

if [[ "${1:-}" != "--run" ]]; then
  echo "Reference script: copy the commands one at a time (see chapter16.md)."
  echo "To run every command in order anyway: bash $0 --run"
  return 0 2>/dev/null || exit 0
fi

# ----- 1.1 Shell completion -----
kubectl completion
# Enables completion only in the shell that runs this line (bash or zsh).
source <(kubectl completion bash)
source <(kubectl completion zsh)
kubectl completion --help

# ----- 1.2 Managing the kubeconfig file -----
kubectl config

# ----- 1.3 Generic commands -----
kubectl apply
kubectl get
kubectl delete
kubectl edit
kubectl create namespace

# ----- 1.4 Creating and parameterizing workloads -----
kubectl run
kubectl run podname --image=imagename
kubectl create deployment
kubectl create deployment nginx --image=nginx
kubectl create cronjob
kubectl create cronjob pinghost --image=busybox \
--schedule="10 * * * *" \
-- sh -c 'ping -c 1 myhost'
kubectl create job
kubectl create job pinghost --image=busybox \
-- sh -c 'ping -c 1 myhost'
kubectl create job pinghost --from=cronjob/pinghost
kubectl scale
kubectl autoscale
kubectl rollout

# ----- 1.5 Configuring workloads -----
kubectl create configmap
kubectl create secret

# ----- 1.6 Exposing Pods -----
kubectl create service
kubectl create service clusterip my-svc \
--tcp=8084:80
kubectl create service nodeport my-svc \
--tcp=8084:80 --node-port=30080
kubectl create service loadbalancer my-svc \
--tcp=8084:80
kubectl create service externalname my-svc \
--external-name=an-svc.domain.com
kubectl expose

# ----- 1.7 Authorization, annotations, and labels -----
kubectl create role
kubectl create clusterrole
kubectl create rolebinding
kubectl create clusterrolebinding
kubectl create serviceaccount
kubectl auth
kubectl annotate
kubectl label

# ----- 1.8 Interacting with the application -----
kubectl attach
kubectl exec
kubectl cp
kubectl describe
kubectl logs
kubectl port-forward
# Note: runs in the foreground until you press Ctrl-C; use another terminal for the next commands.
kubectl port-forward type/name local-port:remote-port
# Note: runs in the foreground until you press Ctrl-C; use another terminal for the next commands.
kubectl proxy
kubectl top

# ----- 1.9 Managing clusters -----
kubectl taint
kubectl uncordon
kubectl cordon
kubectl drain
kubectl certificate
kubectl cluster-info
kubectl version

# ----- 1.10 Getting documentation -----
kubectl api-versions
kubectl api-resources
kubectl explain
kubectl options
kubectl help

# ----- 3.1 Base and overlays -----
# Prerequisite: the file tree shown in the original example: base/ (deployment.yaml, service.yaml,
# kustomization.yaml), plus dev/ and production/ overlays (kustomization.yaml, namespace.yaml,
# resources-patch.yaml).
# REVIEW: the example dev/namespace.yaml has no apiVersion field. Check it before applying.
# Prerequisite (not kubectl): cd base  (the Kustomize base directory from chapter16.md, section 3.1).
kubectl apply -k .
# clean
kubectl delete -k .

# ----- 3.2 Rolling configuration update with configMapGenerator -----
# Prerequisite: the example deployment.yaml (nginx serving /usr/share/nginx/html from the
# ConfigMap static-files), index.html (version 1), and a kustomization.yaml with a
# configMapGenerator for static-files.
kubectl apply -k .
kubectl get deployments.apps nginx -o jsonpath='{.spec.template.spec.volumes[0].configMap.name}'
# Prerequisite (not kubectl): change index.html to 'version 2' (echo 'version 2' > index.html).
kubectl apply -k .
kubectl get deployments.apps nginx -o jsonpath='{.spec.template.spec.volumes[0].configMap.name}'
kubectl rollout history deployment nginx
