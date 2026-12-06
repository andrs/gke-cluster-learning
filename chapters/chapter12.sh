#!/usr/bin/env bash
# Chapter 12 — Persistent Volumes
# kubectl commands from chapter12.md, in the same order (CKA exam practice).
#
# Reference script: run the commands one at a time and read chapter12.md first.
# Only kubectl commands are included. Steps that use gcloud, ssh, openssl, or files on
# the nodes are NOT included; comments point to them where a kubectl command depends on them.
#
# Placeholders (replace them with values from your environment; nothing is guessed here):
#   - 172.25.52.106: IP of the Filestore instance in the example. Use the ipAddresses value from
#     gcloud filestore instances describe.
#   - auto-pvc.yaml: The PVC manifest shown in the original example (disk-rwo-10g, ReadWriteOnce,
#     10Gi).

if [[ "${1:-}" != "--run" ]]; then
  echo "Reference script: copy the commands one at a time (see chapter12.md)."
  echo "To run every command in order anyway: bash $0 --run"
  return 0 2>/dev/null || exit 0
fi

# ----- 2. Claim the volume and share it between Pods -----
# Prerequisite: the example PVC pv-rwx-500g (ReadWriteMany, request 500Gi, limit 1500Gi,
# storageClassName: "") and the two StatefulSets pg (postgres,
# PGDATA=/var/lib/postgresql/data/db-files) and box (busybox, mounting the claim at /mnt).
# REVIEW: the original example refers to the database Pod as db-0, but the StatefulSet is named
# pg, so its Pod is presumably pg-0. In the box StatefulSet manifest, volumes: is also indented
# under the container. Kept unchanged; check both.
kubectl logs db-0
# Inside the container, list /mnt/db-files/ (chapter12.md, section 2).
# Note: opens an interactive shell in the container; type exit to come back.
kubectl exec -it box-0 sh

# ----- 4.2 Create a claim and see the PV created automatically -----
# Prerequisite (not kubectl): GKE cluster "kluster" created and its credentials fetched (chapter12.md, 4.1);
# auto-pvc.yaml written (PVC disk-rwo-10g, ReadWriteOnce, 10Gi).
kubectl apply -f auto-pvc.yaml
kubectl get pvc
kubectl get pv

# ----- 4.3 Release the volume and delete the cluster -----
kubectl delete pvc disk-rwo-10g
kubectl get pv
