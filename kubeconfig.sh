#!/usr/bin/env bash
# Configure kubectl access (kubeconfig context) for GKE cluster "andres-gke".
# Equivalent of the CKA exam-prep Chapter 03 "Accessing the Cluster" (scp/sed/merge/use-context) on GKE.
# Idempotent: safe to re-run.
#
# Usage:
#   ./kubeconfig.sh                 # set up context "andres-gke" (namespace my-ns)
#   ./kubeconfig.sh --add-my-ip     # also add this machine's public IP to the authorized networks
#   NAMESPACE=default ./kubeconfig.sh
#   KUBECONFIG=./andres-gke.kubeconfig ./kubeconfig.sh   # write to a separate file instead of ~/.kube/config
set -euo pipefail

export PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null)}"
export ZONE="${ZONE:-europe-southwest1-a}"
export CLUSTER_NAME="${CLUSTER_NAME:-andres-gke}"
export CONTEXT_NAME="${CONTEXT_NAME:-${CLUSTER_NAME}}"
export NAMESPACE="${NAMESPACE:-my-ns}"
ADD_MY_IP=false
[[ "${1:-}" == "--add-my-ip" ]] && ADD_MY_IP=true

log() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
[[ -n "${PROJECT_ID}" ]] || { echo "PROJECT_ID is empty (gcloud config set project <ID>)"; exit 1; }

# ---------- 1. kubectl + GKE auth plugin ----------
log "Checking kubectl and gke-gcloud-auth-plugin"
if ! command -v kubectl >/dev/null || ! command -v gke-gcloud-auth-plugin >/dev/null; then
  if gcloud components install kubectl gke-gcloud-auth-plugin --quiet 2>/dev/null; then :
  else
    sudo apt-get update -qq
    sudo apt-get install -y kubectl google-cloud-cli-gke-gcloud-auth-plugin
  fi
fi
kubectl version --client
gke-gcloud-auth-plugin --version

# ---------- 2. (optional) authorize this machine's IP on the control plane ----------
if ${ADD_MY_IP}; then
  MY_IP="$(curl -s https://ifconfig.me)"
  [[ "${MY_IP}" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Could not detect public IPv4"; exit 1; }
  CURRENT="$(gcloud container clusters describe "${CLUSTER_NAME}" --zone="${ZONE}" \
    --format='value(masterAuthorizedNetworksConfig.cidrBlocks[].cidrBlock)' | tr ';' ',')"
  if [[ ",${CURRENT}," == *",${MY_IP}/32,"* ]]; then
    log "${MY_IP}/32 already authorized"
  else
    # 'update' REPLACES the list, so keep existing CIDRs and append ours.
    NEW_LIST="${CURRENT:+${CURRENT},}${MY_IP}/32"
    log "Authorizing ${MY_IP}/32 (new list: ${NEW_LIST})"
    gcloud container clusters update "${CLUSTER_NAME}" --zone="${ZONE}" \
      --enable-master-authorized-networks \
      --master-authorized-networks="${NEW_LIST}"
  fi
fi

# ---------- 3. Fetch credentials (replaces scp + sed + merge) ----------
log "Fetching credentials for ${CLUSTER_NAME} (${PROJECT_ID}/${ZONE})"
gcloud container clusters get-credentials "${CLUSTER_NAME}" --zone="${ZONE}" --project="${PROJECT_ID}"

# ---------- 4. Rename context + set default namespace ----------
GKE_CTX="gke_${PROJECT_ID}_${ZONE}_${CLUSTER_NAME}"
if kubectl config get-contexts -o name | grep -qx "${GKE_CTX}"; then
  log "Renaming context ${GKE_CTX} -> ${CONTEXT_NAME}"
  kubectl config delete-context "${CONTEXT_NAME}" >/dev/null 2>&1 || true
  kubectl config rename-context "${GKE_CTX}" "${CONTEXT_NAME}"
fi
kubectl config use-context "${CONTEXT_NAME}"
kubectl config set-context --current --namespace="${NAMESPACE}"

# ---------- 5. Verify ----------
log "Verification"
kubectl config get-contexts
echo "Current context:   $(kubectl config current-context)"
echo "Default namespace: $(kubectl config view --minify -o jsonpath='{..namespace}')"
echo "API server:        $(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')"
kubectl auth can-i '*' '*' --all-namespaces >/dev/null && echo "Access:            cluster-admin" || echo "Access:            limited (check IAM roles)"
kubectl get nodes
log "Done. kubeconfig: ${KUBECONFIG:-$HOME/.kube/config}"
