#!/usr/bin/env bash
# GKE Standard cluster "andres-gke" in Madrid (europe-southwest1).
# Derived from commands.md (CKA exam-prep kubeadm lab, Chapters 01-04, mapped to GKE).
# Idempotent: re-running skips resources that already exist.
#
# Usage:  ./gke-installation.sh            # deploy
#         ./gke-installation.sh cleanup    # delete everything
set -euo pipefail

# ---------- 0. Variables ----------
export PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null)}"
export REGION="${REGION:-europe-southwest1}"
export ZONE="${ZONE:-europe-southwest1-a}"
export CLUSTER_NAME="${CLUSTER_NAME:-andres-gke}"
export NETWORK="${CLUSTER_NAME}-vpc"
export SUBNET="${CLUSTER_NAME}-subnet"
export ROUTER="${CLUSTER_NAME}-router"
export NAT="${CLUSTER_NAME}-nat"
export FW_IAP="${CLUSTER_NAME}-allow-iap-ssh"
export NODE_SA_NAME="${CLUSTER_NAME}-nodes"
export NODE_SA="${NODE_SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"
export MY_IP="${MY_IP:-$(curl -s https://ifconfig.me)}"

[[ -n "${PROJECT_ID}" ]] || { echo "PROJECT_ID is empty"; exit 1; }
[[ "${MY_IP}" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Could not detect public IPv4 (MY_IP=${MY_IP})"; exit 1; }

log() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
exists() { "$@" >/dev/null 2>&1; }

cleanup() {
  log "Deleting all ${CLUSTER_NAME} resources"
  kubectl delete namespace my-ns --ignore-not-found 2>/dev/null || true
  gcloud container clusters delete "${CLUSTER_NAME}" --zone="${ZONE}" --quiet || true
  gcloud compute routers nats delete "${NAT}" --router="${ROUTER}" --region="${REGION}" --quiet || true
  gcloud compute routers delete "${ROUTER}" --region="${REGION}" --quiet || true
  gcloud compute firewall-rules delete "${FW_IAP}" --quiet || true
  gcloud compute networks subnets delete "${SUBNET}" --region="${REGION}" --quiet || true
  gcloud compute networks delete "${NETWORK}" --quiet || true
  for ROLE in roles/container.defaultNodeServiceAccount roles/artifactregistry.reader; do
    gcloud projects remove-iam-policy-binding "${PROJECT_ID}" \
      --member="serviceAccount:${NODE_SA}" --role="${ROLE}" --condition=None --quiet >/dev/null || true
  done
  gcloud iam service-accounts delete "${NODE_SA}" --quiet || true
  exit 0
}
[[ "${1:-}" == "cleanup" ]] && cleanup

# ---------- 1. gcloud config + APIs (Ch. 1) ----------
log "Configuring gcloud for project ${PROJECT_ID}"
gcloud config set project "${PROJECT_ID}"
gcloud config set compute/region "${REGION}"
gcloud config set compute/zone "${ZONE}"
# Enable only APIs that are not already on (avoids needing serviceusage.services.enable when pre-enabled).
ENABLED_APIS="$(gcloud services list --enabled --format='value(config.name)')"
for API in container.googleapis.com compute.googleapis.com iam.googleapis.com iap.googleapis.com; do
  if grep -qx "${API}" <<<"${ENABLED_APIS}"; then
    echo "API ${API} already enabled"
  elif ! gcloud services enable "${API}"; then
    if [[ "${API}" == "iap.googleapis.com" ]]; then
      echo "WARNING: could not enable ${API}; SSH to nodes via IAP (Ch. 2 kubelet checks) will not work until it is enabled."
    else
      echo "ERROR: required API ${API} is not enabled and cannot be enabled by $(gcloud config get-value account)"; exit 1
    fi
  fi
done

# ---------- 2. Network (Ch. 1) ----------
log "VPC ${NETWORK}"
exists gcloud compute networks describe "${NETWORK}" || \
  gcloud compute networks create "${NETWORK}" --subnet-mode=custom

log "Subnet ${SUBNET} (nodes 10.240.0.0/24, pods 10.244.0.0/16, services 10.96.0.0/20)"
exists gcloud compute networks subnets describe "${SUBNET}" --region="${REGION}" || \
  gcloud compute networks subnets create "${SUBNET}" \
    --network="${NETWORK}" \
    --region="${REGION}" \
    --range=10.240.0.0/24 \
    --secondary-range=pods=10.244.0.0/16,services=10.96.0.0/20 \
    --enable-private-ip-google-access

log "Firewall ${FW_IAP} (SSH via IAP only)"
exists gcloud compute firewall-rules describe "${FW_IAP}" || \
  gcloud compute firewall-rules create "${FW_IAP}" \
    --network="${NETWORK}" \
    --direction=INGRESS \
    --action=ALLOW \
    --rules=tcp:22 \
    --source-ranges=35.235.240.0/20

log "Cloud Router + Cloud NAT"
exists gcloud compute routers describe "${ROUTER}" --region="${REGION}" || \
  gcloud compute routers create "${ROUTER}" --network="${NETWORK}" --region="${REGION}"
exists gcloud compute routers nats describe "${NAT}" --router="${ROUTER}" --region="${REGION}" || \
  gcloud compute routers nats create "${NAT}" \
    --router="${ROUTER}" \
    --region="${REGION}" \
    --auto-allocate-nat-external-ips \
    --nat-all-subnet-ip-ranges \
    --enable-logging

# ---------- 3. Least-privilege node SA ----------
log "Node service account ${NODE_SA}"
if ! exists gcloud iam service-accounts describe "${NODE_SA}"; then
  gcloud iam service-accounts create "${NODE_SA_NAME}" --display-name="GKE ${CLUSTER_NAME} node SA"
  sleep 15   # IAM propagation
fi
for ROLE in roles/container.defaultNodeServiceAccount roles/artifactregistry.reader; do
  gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
    --member="serviceAccount:${NODE_SA}" --role="${ROLE}" --condition=None --quiet >/dev/null
done

# ---------- 4. GKE Standard cluster ----------
log "GKE cluster ${CLUSTER_NAME} (takes ~5-8 min)"
exists gcloud container clusters describe "${CLUSTER_NAME}" --zone="${ZONE}" || \
  gcloud container clusters create "${CLUSTER_NAME}" \
    --zone="${ZONE}" \
    --release-channel=regular \
    --num-nodes=2 \
    --machine-type=e2-standard-2 \
    --image-type=COS_CONTAINERD \
    --disk-type=pd-balanced \
    --disk-size=100 \
    --network="${NETWORK}" \
    --subnetwork="${SUBNET}" \
    --enable-ip-alias \
    --cluster-secondary-range-name=pods \
    --services-secondary-range-name=services \
    --enable-private-nodes \
    --master-ipv4-cidr=172.16.0.0/28 \
    --enable-master-authorized-networks \
    --master-authorized-networks="${MY_IP}/32" \
    --enable-dataplane-v2 \
    --workload-pool="${PROJECT_ID}.svc.id.goog" \
    --workload-metadata=GKE_METADATA \
    --service-account="${NODE_SA}" \
    --enable-shielded-nodes \
    --shielded-secure-boot \
    --shielded-integrity-monitoring \
    --enable-autoupgrade \
    --enable-autorepair \
    --logging=SYSTEM,WORKLOAD \
    --monitoring=SYSTEM

# ---------- 5. kubectl + credentials (Ch. 3) ----------
log "kubectl + gke-gcloud-auth-plugin"
if ! command -v kubectl >/dev/null || ! command -v gke-gcloud-auth-plugin >/dev/null; then
  if gcloud components list >/dev/null 2>&1 && gcloud components install kubectl gke-gcloud-auth-plugin --quiet 2>/dev/null; then :
  else
    sudo apt-get update -qq
    sudo apt-get install -y kubectl google-cloud-cli-gke-gcloud-auth-plugin
  fi
fi
kubectl version --client
gke-gcloud-auth-plugin --version

log "Fetching credentials and renaming context to ${CLUSTER_NAME}"
gcloud container clusters get-credentials "${CLUSTER_NAME}" --zone="${ZONE}" --project="${PROJECT_ID}"
GKE_CTX="gke_${PROJECT_ID}_${ZONE}_${CLUSTER_NAME}"
if kubectl config get-contexts -o name | grep -qx "${GKE_CTX}"; then
  kubectl config delete-context "${CLUSTER_NAME}" >/dev/null 2>&1 || true
  kubectl config rename-context "${GKE_CTX}" "${CLUSTER_NAME}"
fi
kubectl config use-context "${CLUSTER_NAME}"
kubectl get nodes -o wide

# ---------- 6. Cluster components (Ch. 2) ----------
log "kube-system pods"
kubectl cluster-info
kubectl get pods -n kube-system

# ---------- 7. Kubernetes resources (Ch. 4) ----------
log "Namespace my-ns + nginx Deployment/Service + annotation"
kubectl create namespace my-ns --dry-run=client -o yaml | kubectl apply -f -
kubectl config set-context --current --namespace=my-ns

cat <<'EOF' | kubectl apply -n my-ns -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: nginx
spec:
  replicas: 2
  selector:
    matchLabels:
      app: nginx
  template:
    metadata:
      labels:
        app: nginx
    spec:
      containers:
      - name: nginx
        image: nginx
        ports:
        - containerPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: nginx
spec:
  selector:
    app: nginx
  ports:
  - port: 80
    targetPort: 80
EOF

kubectl annotate deployments.apps nginx mytool/mem-size=1G -n my-ns --overwrite
kubectl rollout status deployment/nginx -n my-ns --timeout=180s

# ---------- Verification ----------
log "Verification"
gcloud container clusters describe "${CLUSTER_NAME}" --zone="${ZONE}" \
  --format="table(name,status,currentMasterVersion,currentNodeVersion,currentNodeCount,location)"
kubectl get pods -l app=nginx -A -o wide
kubectl get svc nginx -n my-ns
kubectl get deployment nginx -n my-ns -o jsonpath='{.metadata.annotations}'; echo
log "Done. Cleanup with: $0 cleanup"
