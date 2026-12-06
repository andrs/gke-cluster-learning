#!/usr/bin/env bash
# Destroy every resource created by gke-installation.sh / kubeconfig.sh for the "andres-gke" cluster.
#
# Cloud resources (project from gcloud config, or $PROJECT_ID):
#   - GKE cluster andres-gke (its node pool, node VMs, auto-created firewall rules,
#     and the Kubernetes objects inside it, e.g. namespace my-ns / nginx)
#   - Leftover persistent disks named gke-andres-gke-*  (e.g. from PVCs)
#   - Cloud NAT andres-gke-nat and Cloud Router andres-gke-router (releases auto-allocated NAT IPs)
#   - All firewall rules on the andres-gke-vpc network (incl. andres-gke-allow-iap-ssh)
#   - Custom routes on the network, subnet andres-gke-subnet, VPC andres-gke-vpc
#   - IAM bindings of andres-gke-nodes SA and the SA itself
# Local:
#   - kubeconfig context/cluster/user entries for andres-gke
#   - (optional, --purge-local-tools) kubectl + gke-gcloud-auth-plugin apt packages
#
# Usage:
#   ./destroy-gke.sh --dry-run              # show what exists, delete nothing
#   ./destroy-gke.sh                        # asks you to type the cluster name to confirm
#   ./destroy-gke.sh --yes                  # no confirmation prompt
#   ./destroy-gke.sh --yes --purge-local-tools
set -uo pipefail   # no -e: keep going if one resource is already gone

# ---------- Variables (must match gke-installation.sh) ----------
PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null)}"
REGION="${REGION:-europe-southwest1}"
ZONE="${ZONE:-europe-southwest1-a}"
CLUSTER_NAME="${CLUSTER_NAME:-andres-gke}"
NETWORK="${CLUSTER_NAME}-vpc"
SUBNET="${CLUSTER_NAME}-subnet"
ROUTER="${CLUSTER_NAME}-router"
NAT="${CLUSTER_NAME}-nat"
NODE_SA="${CLUSTER_NAME}-nodes@${PROJECT_ID}.iam.gserviceaccount.com"
NODE_SA_ROLES=(roles/container.defaultNodeServiceAccount roles/artifactregistry.reader)
KUBE_CTX="${CLUSTER_NAME}"
GKE_ENTRY="gke_${PROJECT_ID}_${ZONE}_${CLUSTER_NAME}"

DRY_RUN=false; ASSUME_YES=false; PURGE_TOOLS=false
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=true ;;
    --yes|-y) ASSUME_YES=true ;;
    --purge-local-tools) PURGE_TOOLS=true ;;
    -h|--help) sed -n '2,22p' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg"; exit 1 ;;
  esac
done

[[ -n "${PROJECT_ID}" ]] || { echo "PROJECT_ID is empty (gcloud config set project <ID>)"; exit 1; }

log()  { printf '\n\033[1;31m==> %s\033[0m\n' "$*"; }
info() { printf '    %s\n' "$*"; }
exists() { "$@" >/dev/null 2>&1; }
run() { if $DRY_RUN; then info "[dry-run] $*"; else "$@"; fi; }

# ---------- Inventory ----------
log "Inventory in project ${PROJECT_ID}"
exists gcloud container clusters describe "${CLUSTER_NAME}" --zone="${ZONE}" && info "cluster:   ${CLUSTER_NAME} (${ZONE})" || info "cluster:   (none)"
DISKS="$(gcloud compute disks list --filter="name~^gke-${CLUSTER_NAME}-" --format='csv[no-heading](name,zone.basename())' 2>/dev/null)"
info "disks:     ${DISKS:-(none)}"
exists gcloud compute routers nats describe "${NAT}" --router="${ROUTER}" --region="${REGION}" && info "nat:       ${NAT}" || info "nat:       (none)"
exists gcloud compute routers describe "${ROUTER}" --region="${REGION}" && info "router:    ${ROUTER}" || info "router:    (none)"
FIREWALLS="$(gcloud compute firewall-rules list --filter="network~/${NETWORK}\$" --format='value(name)' 2>/dev/null)"
info "firewalls: $(echo ${FIREWALLS:-(none)})"
ROUTES="$(gcloud compute routes list --filter="network~/${NETWORK}\$ AND NOT name~^default-route" --format='value(name)' 2>/dev/null)"
info "routes:    $(echo ${ROUTES:-(none)})"
exists gcloud compute networks subnets describe "${SUBNET}" --region="${REGION}" && info "subnet:    ${SUBNET}" || info "subnet:    (none)"
exists gcloud compute networks describe "${NETWORK}" && info "vpc:       ${NETWORK}" || info "vpc:       (none)"
exists gcloud iam service-accounts describe "${NODE_SA}" && info "node SA:   ${NODE_SA}" || info "node SA:   (none)"
kubectl config get-contexts -o name 2>/dev/null | grep -qx "${KUBE_CTX}" && info "kubeconfig context: ${KUBE_CTX}" || info "kubeconfig context: (none)"

if $DRY_RUN; then log "Dry run only: nothing was deleted."; exit 0; fi

# ---------- Confirmation ----------
if ! $ASSUME_YES; then
  echo
  read -r -p "This PERMANENTLY deletes the resources above in project '${PROJECT_ID}'. Type the cluster name (${CLUSTER_NAME}) to continue: " ANSWER
  [[ "${ANSWER}" == "${CLUSTER_NAME}" ]] || { echo "Aborted."; exit 1; }
fi

# ---------- 1. GKE cluster (removes nodes, node pool, GKE firewall rules, all k8s objects) ----------
log "Deleting GKE cluster ${CLUSTER_NAME} (takes several minutes)"
if exists gcloud container clusters describe "${CLUSTER_NAME}" --zone="${ZONE}"; then
  run gcloud container clusters delete "${CLUSTER_NAME}" --zone="${ZONE}" --quiet
else info "already gone"; fi

# ---------- 2. Leftover persistent disks (e.g. dynamically provisioned PVs) ----------
log "Deleting leftover disks gke-${CLUSTER_NAME}-*"
DISKS="$(gcloud compute disks list --filter="name~^gke-${CLUSTER_NAME}-" --format='csv[no-heading](name,zone.basename())' 2>/dev/null)"
if [[ -n "${DISKS}" ]]; then
  while IFS=, read -r D Z; do run gcloud compute disks delete "$D" --zone="$Z" --quiet; done <<<"${DISKS}"
else info "none"; fi

# ---------- 3. Cloud NAT + Cloud Router ----------
log "Deleting Cloud NAT ${NAT} and Cloud Router ${ROUTER}"
exists gcloud compute routers nats describe "${NAT}" --router="${ROUTER}" --region="${REGION}" && \
  run gcloud compute routers nats delete "${NAT}" --router="${ROUTER}" --region="${REGION}" --quiet || info "NAT already gone"
exists gcloud compute routers describe "${ROUTER}" --region="${REGION}" && \
  run gcloud compute routers delete "${ROUTER}" --region="${REGION}" --quiet || info "router already gone"

# ---------- 4. Firewall rules and custom routes on the VPC ----------
log "Deleting firewall rules and custom routes on ${NETWORK}"
FIREWALLS="$(gcloud compute firewall-rules list --filter="network~/${NETWORK}\$" --format='value(name)' 2>/dev/null)"
[[ -n "${FIREWALLS}" ]] && run gcloud compute firewall-rules delete ${FIREWALLS} --quiet || info "no firewall rules"
ROUTES="$(gcloud compute routes list --filter="network~/${NETWORK}\$ AND NOT name~^default-route" --format='value(name)' 2>/dev/null)"
[[ -n "${ROUTES}" ]] && run gcloud compute routes delete ${ROUTES} --quiet || info "no custom routes"

# ---------- 5. Subnet + VPC ----------
log "Deleting subnet ${SUBNET} and VPC ${NETWORK}"
exists gcloud compute networks subnets describe "${SUBNET}" --region="${REGION}" && \
  run gcloud compute networks subnets delete "${SUBNET}" --region="${REGION}" --quiet || info "subnet already gone"
exists gcloud compute networks describe "${NETWORK}" && \
  run gcloud compute networks delete "${NETWORK}" --quiet || info "VPC already gone"

# ---------- 6. Node service account + its IAM bindings ----------
log "Removing IAM bindings and deleting ${NODE_SA}"
for ROLE in "${NODE_SA_ROLES[@]}"; do
  gcloud projects remove-iam-policy-binding "${PROJECT_ID}" \
    --member="serviceAccount:${NODE_SA}" --role="${ROLE}" --condition=None --quiet >/dev/null 2>&1 \
    && info "removed ${ROLE}" || info "${ROLE}: binding not present"
done
exists gcloud iam service-accounts describe "${NODE_SA}" && \
  run gcloud iam service-accounts delete "${NODE_SA}" --quiet || info "SA already gone"

# ---------- 7. Local kubeconfig entries ----------
log "Cleaning local kubeconfig (${KUBECONFIG:-$HOME/.kube/config})"
if command -v kubectl >/dev/null; then
  [[ "$(kubectl config current-context 2>/dev/null)" == "${KUBE_CTX}" ]] && kubectl config unset current-context >/dev/null
  kubectl config delete-context "${KUBE_CTX}"  >/dev/null 2>&1 && info "deleted context ${KUBE_CTX}"  || info "context not present"
  kubectl config delete-context "${GKE_ENTRY}" >/dev/null 2>&1 && info "deleted context ${GKE_ENTRY}" || true
  kubectl config delete-cluster "${GKE_ENTRY}" >/dev/null 2>&1 && info "deleted cluster ${GKE_ENTRY}" || info "cluster entry not present"
  kubectl config delete-user    "${GKE_ENTRY}" >/dev/null 2>&1 && info "deleted user ${GKE_ENTRY}"    || info "user entry not present"
  # If nothing is left, remove the file: an empty kubeconfig has "clusters: null" etc.,
  # which gcloud cannot parse ("Invalid type for 'None'") on the next get-credentials.
  KCFG="${KUBECONFIG:-$HOME/.kube/config}"
  if [[ "${KCFG}" != *:* && -f "${KCFG}" && -z "$(kubectl config get-contexts -o name 2>/dev/null)" ]]; then
    rm -f "${KCFG}" && info "kubeconfig is now empty; removed ${KCFG}"
  fi
fi

# ---------- 8. (optional) local tools installed by the scripts ----------
if $PURGE_TOOLS; then
  log "Removing kubectl and gke-gcloud-auth-plugin"
  sudo apt-get remove -y kubectl google-cloud-cli-gke-gcloud-auth-plugin || true
fi

# ---------- Verification ----------
log "Verification (all should be empty)"
gcloud container clusters list --filter="name=${CLUSTER_NAME}" --format='value(name)'
gcloud compute networks list --filter="name=${NETWORK}" --format='value(name)'
gcloud compute firewall-rules list --filter="network~/${NETWORK}\$" --format='value(name)'
gcloud compute disks list --filter="name~^gke-${CLUSTER_NAME}-" --format='value(name)'
gcloud iam service-accounts list --filter="email=${NODE_SA}" --format='value(email)'
log "Done."
