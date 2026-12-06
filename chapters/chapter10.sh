#!/usr/bin/env bash
# Chapter 10 — Discovery and Load Balancing
# kubectl commands from chapter10.md, in the same order (CKA exam practice).
#
# Reference script: run the commands one at a time and read chapter10.md first.
# Only kubectl commands are included. Steps that use gcloud, ssh, openssl, or files on
# the nodes are NOT included; comments point to them where a kubectl command depends on them.
#
# Placeholders (replace them with values from your environment; nothing is guessed here):
#   - HTTP_PORT, HTTPS_PORT: NodePorts of the Ingress controller (example values 32351 and 31296; read
#     yours from kubectl get services -n ingress-nginx).
#   - WORKER_IP: Public IP of worker-0, set by the command in 3.2.

if [[ "${1:-}" != "--run" ]]; then
  echo "Reference script: copy the commands one at a time (see chapter10.md)."
  echo "To run every command in order anyway: bash $0 --run"
  return 0 2>/dev/null || exit 0
fi

# ----- 1.1 Expose a Deployment -----
# REVIEW: the command exposes the Deployment nginx, which creates a Service named nginx. The
# example sample output and the test that follows (1.2) use a Service named webapp, as in its
# declarative manifest (metadata.name: webapp, selector app: nginx). Make sure the Service name
# you test matches the one you created.
kubectl create deployment nginx --image=nginx
kubectl expose deployment nginx --port 80
kubectl get services

# ----- 1.2 Test the Service from another Pod -----
kubectl run \
  --image=busybox box \
   sh -- -c 'sleep $((10**10))'
# Inside the box container, call the Service with wget, then exit (chapter10.md, section 1.2).
# Note: opens an interactive shell in the container; type exit to come back.
kubectl exec -it box sh

# ----- 2. Selectors, readiness, and endpoints -----
kubectl get endpoints nginx
kubectl get endpoints nginx -o yaml

# ----- 2.1 ClusterIP DNS -----
kubectl exec -it box cat /etc/resolv.conf

# ----- 3.1 Install the nginx Ingress controller -----
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v0.34.1/deploy/static/provider/baremetal/deploy.yaml
kubectl get services -n ingress-nginx

# ----- 3.3 Route all traffic to one application -----
# Prerequisite (not kubectl): firewall rule for $HTTP_PORT/$HTTPS_PORT and the WORKER_IP variable; the curl tests
# for each step are in chapter10.md, section 3.
kubectl create deployment webapp --image=httpd
kubectl expose deployment webapp --port 80
kubectl apply -f - <<EOF
apiVersion: extensions/v1beta1
kind: Ingress
metadata:
  name: webapp-ingress
spec:
  backend:
    serviceName: webapp
    servicePort: 80
EOF

# ----- 3.4 Route by hostname to several applications -----
kubectl create deployment echo --image=kennship/http-echo
kubectl expose deployment echo --port 3000
kubectl delete ingress webapp-ingress
kubectl apply -f - <<EOF
apiVersion: extensions/v1beta1
kind: Ingress
metadata:
  name: plex-ingress
spec:
  rules:
  - host: webapp.com
    http:
      paths:
      - path: /
        backend:
          serviceName: webapp
          servicePort: 80
  - host: echo.com
    http:
      paths:
      - path: /
        backend:
          serviceName: echo
          servicePort: 3000
EOF

# ----- 3.5 HTTPS with your own certificate -----
# REVIEW: the original example gives no command to apply the updated plex-ingress manifest with
# the tls section. You need to apply it before running these checks.
# Prerequisite (not kubectl): generate echo-ingress-tls.crt and echo-ingress-tls.key with openssl
# (chapter10.md, section 3.5).
kubectl create secret tls echo-ingress-tls \
    --key echo-ingress-tls.key \
    --cert echo-ingress-tls.crt
