#!/usr/bin/env bash
# Chapter 11 — Security
# kubectl commands from chapter11.md, in the same order (CKA exam practice).
#
# Reference script: run the commands one at a time and read chapter11.md first.
# Only kubectl commands are included. Steps that use gcloud, ssh, openssl, or files on
# the nodes are NOT included; comments point to them where a kubectl command depends on them.
#
# Placeholders (replace them with values from your environment; nothing is guessed here):
#   - userconfig, saconfig: kubeconfig files built for the user or service account
#     (--kubeconfig=<file> makes kubectl use that file instead of ~/.kube/config).
#   - CLUSTER_ENDPOINT, CLUSTER_CA, CLUSTER_NAME, USER_NAME, SECRET_NAME, TOKEN, CSR: Shell variables
#     set by earlier commands in the same sequence.
#   - box-deployment-xxxxxxxxxx-yyyyy: Pod name of the box-deployment Deployment.
#   - <path/to/.docker/config.json>: Path to your Docker config file.
#   - $DOCKER_REGISTRY_SERVER, $DOCKER_USER, $DOCKER_PASSWORD, $DOCKER_EMAIL: Your registry details.
#   - yourlogin/test: Your private image.

if [[ "${1:-}" != "--run" ]]; then
  echo "Reference script: copy the commands one at a time (see chapter11.md)."
  echo "To run every command in order anyway: bash $0 --run"
  return 0 2>/dev/null || exit 0
fi

# ----- 1.2 Admin: submit, approve, and extract the certificate -----
# REVIEW: in the original example, the line user-csr after each kubectl get
# certificatesigningrequests.certificates.k8s.io and the | base64 --decode > user.crt part of the
# last command are printed on separate lines with no \. They are joined here as single commands;
# confirm this is what you intend.
# Prerequisite (not kubectl): user.key and user.csr created with openssl, CSR exported, and user-csr.yaml
# written with the heredoc shown in chapter11.md, sections 1.1 and 1.2.
# Insert CSR data into the template and apply it
cat user-csr.yaml | envsubst | kubectl apply -f -
# Verify CSR resource is created
kubectl get certificatesigningrequests.certificates.k8s.io user-csr
# Approve the certificate
kubectl certificate approve user-csr
# Verify CSR is approved ans issued
kubectl get certificatesigningrequests.certificates.k8s.io user-csr
# Extract the issued certificate
kubectl get csr user-csr -o jsonpath='{.status.certificate}' | base64 --decode > user.crt

# ----- 1.3 Admin: build the user's kubeconfig -----
CLUSTER_ENDPOINT=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.server}')
CLUSTER_CA=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')
CLUSTER_NAME=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].name}')
# Prerequisite (not kubectl): decode $CLUSTER_CA into ./cluster.crt (chapter11.md).
kubectl --kubeconfig=userconfig config set-cluster $CLUSTER_NAME \
   --server=$CLUSTER_ENDPOINT \
   --certificate-authority=cluster.crt --embed-certs
# Prerequisite (not kubectl): USER_NAME=user
kubectl --kubeconfig=userconfig config set-credentials $USER_NAME \
   --client-certificate=user.crt --embed-certs
kubectl --kubeconfig=userconfig config set-context default \
   --cluster=$CLUSTER_NAME \
   --user=$USER_NAME \
   --namespace=default
kubectl --kubeconfig=userconfig config use-context default

# ----- 1.4 Admin: allow the user to read nodes -----
kubectl create clusterrole nodes-read \
   --verb=get,list,watch --resource=nodes
kubectl create clusterrolebinding user-nodes-read \
   --clusterrole=nodes-read --user=user

# ----- 1.5 User: add the private key and test -----
# Prerequisite (not kubectl): USER_NAME=user (set again by the user on their machine)
kubectl --kubeconfig=userconfig config set-credentials $USER_NAME  \
   --client-key=user.key --embed-certs
kubectl --kubeconfig=userconfig get nodes
kubectl --kubeconfig=userconfig get pods

# ----- 2.1 Create the password file and restart the API server -----
# Prerequisite (not kubectl): on the controller, create /etc/kubernetes/pki/basic-auth and add
# --basic-auth-file=/etc/kubernetes/pki/basic-auth to kube-apiserver.yaml (chapter11.md, 2.1).
kubectl get pods -n kube-system kube-apiserver-controller

# ----- 2.2 Build the user's kubeconfig (username/password credentials) -----
CLUSTER_ENDPOINT=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.server}')
CLUSTER_CA=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')
CLUSTER_NAME=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].name}')
# Prerequisite (not kubectl): decode $CLUSTER_CA into ./cluster.crt (chapter11.md).
kubectl --kubeconfig=userconfig config set-cluster $CLUSTER_NAME \
   --server=$CLUSTER_ENDPOINT \
   --certificate-authority=cluster.crt --embed-certs
# Prerequisite (not kubectl): USER_NAME=cka-user
kubectl --kubeconfig=userconfig config set-credentials $USER_NAME \
   --username=cka-user --password=mypassword
kubectl --kubeconfig=userconfig config set-context default \
   --cluster=$CLUSTER_NAME \
   --user=$USER_NAME \
   --namespace=default
kubectl --kubeconfig=userconfig config use-context default

# ----- 2.3 Authorize and test -----
kubectl create clusterrole nodes-read \
   --verb=get,list,watch --resource=nodes
kubectl create clusterrolebinding cka-user-nodes-read \
   --clusterrole=nodes-read --user=cka-user
kubectl --kubeconfig=userconfig get nodes
kubectl --kubeconfig=userconfig get pods

# ----- 3.1 Create the token file and restart the API server -----
# Prerequisite (not kubectl): on the controller, create /etc/kubernetes/pki/tokens and add
# --token-auth-file=/etc/kubernetes/pki/tokens to kube-apiserver.yaml (chapter11.md, 3.1).
kubectl get pods -n kube-system kube-apiserver-controller

# ----- 3.2 Build the user's kubeconfig (token credentials) -----
CLUSTER_ENDPOINT=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.server}')
CLUSTER_CA=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')
CLUSTER_NAME=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].name}')
# Prerequisite (not kubectl): decode $CLUSTER_CA into ./cluster.crt (chapter11.md).
kubectl --kubeconfig=userconfig config set-cluster $CLUSTER_NAME \
   --server=$CLUSTER_ENDPOINT \
   --certificate-authority=cluster.crt --embed-certs
# Prerequisite (not kubectl): USER_NAME=foobar
kubectl --kubeconfig=userconfig config set-credentials $USER_NAME \
   --token=22C1192A24CE822DDB2CB578BBBD8
kubectl --kubeconfig=userconfig config set-context default \
   --cluster=$CLUSTER_NAME \
   --user=$USER_NAME \
   --namespace=default
kubectl --kubeconfig=userconfig config use-context default

# ----- 3.3 Authorize and test -----
kubectl create clusterrole nodes-read \
   --verb=get,list,watch --resource=nodes
kubectl create clusterrolebinding foobar-nodes-read \
   --clusterrole=nodes-read --user=foobar
kubectl --kubeconfig=userconfig get nodes
kubectl --kubeconfig=userconfig get pods

# ----- 4.1 Create a service account and grant it node read access -----
# REVIEW: the last command is printed over two lines without a \ line continuation. Run as shown,
# the shell treats the second line as a separate (invalid) command. The command is kept exactly as
# in the original example.
# Create a service account for a kubectl pod
kubectl create serviceaccount kubectl
# Get the name of the associated secret
SECRET_NAME=$(kubectl get sa kubectl -o jsonpath='{.secrets[0].name}')
# Show the secret contents
kubectl get secret $SECRET_NAME -o yaml
# Create the nodes-read cluster role
kubectl create clusterrole nodes-read \
   --verb=get,list,watch --resource=nodes
# Bind the nodes-read role to the service account kubectl in default namespace
kubectl create clusterrolebinding default-kubectl-nodes-read
   --clusterrole=nodes-read --serviceaccount=default:kubectl

# ----- 4.2 Test from inside a Pod -----
# Execute kubectl container with kubectl service account
kubectl run kubectl \
   --image=bitnami/kubectl:latest \
   --serviceaccount=kubectl \
   --command sh -- -c "sleep $((10**10))"
# Connect into the kubectl container
# Note: opens an interactive shell in the container; type exit to come back.
kubectl exec -it kubectl bash
# The next commands run INSIDE the kubectl container opened above.
# Get nodes
kubectl get nodes
# Try to get pods
kubectl get pods

# ----- 4.3 Use the service account token from outside the cluster -----
CLUSTER_ENDPOINT=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.server}')
CLUSTER_CA=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')
CLUSTER_NAME=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].name}')
# Prerequisite (not kubectl): decode $CLUSTER_CA into ./cluster.crt (chapter11.md).
kubectl --kubeconfig=saconfig config set-cluster $CLUSTER_NAME \
   --server=$CLUSTER_ENDPOINT \
   --certificate-authority=cluster.crt --embed-certs
SECRET_NAME=$(kubectl get sa kubectl -o jsonpath='{.secrets[0].name}')
# Prerequisite (not kubectl): USER_NAME=kubectl (set before this line in chapter11.md)
TOKEN=$(kubectl get secrets $SECRET_NAME -o jsonpath='{.data.token}' | base64 -d)
kubectl --kubeconfig=saconfig config set-credentials $USER_NAME \
   --token=$TOKEN
kubectl --kubeconfig=saconfig config set-context default \
   --cluster=$CLUSTER_NAME \
   --user=$USER_NAME \
   --namespace=default
kubectl --kubeconfig=saconfig config use-context default
# List the nodes
kubectl --kubeconfig=saconfig get nodes
# Try to list the pods
kubectl --kubeconfig=saconfig get pods

# ----- 5.1 List resources, API groups, and verbs -----
kubectl api-resources -o wide

# ----- 5.2 RBAC example: role-read -----
kubectl create role role-read --verb=get,list --resource="*.*"
kubectl create rolebinding role-read --role=role-read --user=user
# Prerequisite (not kubectl): export KUBECONFIG=userconfig  -> the next commands run as the user (authorized requests).
kubectl get pods kubectl # get core/pods
kubectl get pods # list core/pods
kubectl get deployments # list extensions/deployments
# Still as the user (chapter11.md repeats: export KUBECONFIG=userconfig): requests that are NOT authorized.
kubectl get namespaces # namespaces are cluster-scope
kubectl delete pods kubectl # delete not in verbs
kubectl get pods -n kube-system # not in default namespace
# Prerequisite (not kubectl): unset KUBECONFIG  -> back to the admin.
kubectl delete rolebinding role-read
kubectl delete role role-read

# ----- 5.3 RBAC example: role-create-pod -----
kubectl create role role-create-pod --resource=pods --verb=create
kubectl create rolebinding role-create-pod --role=role-create-pod  --user=user
# Prerequisite (not kubectl): export KUBECONFIG=userconfig  -> the next command runs as the user (authorized).
kubectl run nginx --image=nginx # create core/pods
# Still as the user (chapter11.md repeats: export KUBECONFIG=userconfig): requests that are NOT authorized.
kubectl get pods # list verb
kubectl get pods nginx # get verb
kubectl create deployment nginx --image=nginx # extensions/deployments
kubectl run nginx --image=nginx -n other # other namespace
# Prerequisite (not kubectl): unset KUBECONFIG  -> back to the admin.
kubectl delete rolebinding role-create-pod
kubectl delete role role-create-pod

# ----- 5.4 RBAC example: cluster-role-read -----
# REVIEW: the cleanup commands delete a rolebinding and a role named cluster-role-read, but this
# example created a clusterrolebinding and a clusterrole. As written in the original example, they
# would not find those objects. Kept unchanged.
kubectl create clusterrole cluster-role-read --resource="*.*" --verb=get,list
kubectl create clusterrolebinding cluster-role-read --clusterrole=cluster-role-read --user=user
# Prerequisite (not kubectl): export KUBECONFIG=userconfig  -> the next commands run as the user (authorized requests).
kubectl get pods kubectl # get core/pods
kubectl get pods # list core/pods
kubectl get pods -n kube-system # list core/pods in other namespace
kubectl get pods -A # list core/pods across all namespaces
kubectl get deployments # list extensions/deployments
kubectl get nodes # list (non-namespaced) nodes
# Still as the user (chapter11.md repeats: export KUBECONFIG=userconfig): request that is NOT authorized.
kubectl delete pods kubectl # delete not in verbs
# Prerequisite (not kubectl): unset KUBECONFIG  -> back to the admin.
kubectl delete rolebinding cluster-role-read
kubectl delete role cluster-role-read

# ----- 7.1 Before any policy: both servers are reachable -----
# Inside the container, call httpd-service and nginx-service with wget (chapter11.md, 7.1).
# Note: opens an interactive shell in the container; type exit to come back.
kubectl exec -it box-deployment-xxxxxxxxxx-yyyyy sh

# ----- 7.2 After the deny-all-ingress policy (netpol) -----
# Prerequisite: the deny-all-ingress NetworkPolicy "netpol" is applied (manifest in chapter11.md).
# Inside the container, call both Services again with wget: no reply expected (7.2).
# Note: opens an interactive shell in the container; type exit to come back.
kubectl exec -it box-deployment-xxxxxxxxxx-yyyyy sh

# ----- 8.1 Create a registry Secret -----
kubectl create secret generic regcred \
    --from-file=.dockerconfigjson=<path/to/.docker/config.json> \
    --type=kubernetes.io/dockerconfigjson
kubectl create secret docker-registry regcred \
   --docker-server=$DOCKER_REGISTRY_SERVER \
   --docker-username=$DOCKER_USER \
   --docker-password=$DOCKER_PASSWORD \
   --docker-email=$DOCKER_EMAIL

# ----- 8.2 A downloaded image can be used by any Pod on that node -----
# Prerequisite: box.yaml, a Deployment that uses imagePullSecrets: regcred (chapter11.md, 8.1).
kubectl apply -f box.yaml
kubectl get pods -o wide
kubectl delete -f box.yaml
kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  labels:
    app: box
  name: box
spec:
  replicas: 2
  selector:
    matchLabels:
      app: box
  template:
    metadata:
      labels:
        app: box
    spec:
      containers:
      - image: yourlogin/test
        name: box
        imagePullPolicy: IfNotPresent
EOF
kubectl get pods -o wide

# ----- 8.3 Pre-pull the image on a node -----
# Prerequisite (not kubectl): on worker-1, log in to the registry and pull yourlogin/test (chapter11.md, 8.3).
kubectl get pods -o wide

# ----- 8.4 Give registry credentials to kubelet -----
# No kubectl commands in this section. Not kubectl: on the node, copy the Docker config to
# /var/lib/kubelet/ and restart kubelet (chapter11.md, 8.4; see the review note there).
