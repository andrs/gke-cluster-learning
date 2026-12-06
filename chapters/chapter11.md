# Chapter 11 — Security

Every request to Kubernetes is first **authenticated**, as a normal user or a service account, and then **authorized**. You can also limit what containers can do on the host with **security contexts**, and on the network with **network policies**.

**Placeholders and variables in this chapter**
| Name | Meaning |
|---|---|
| `userconfig`, `saconfig` | kubeconfig files built for the user or service account (`--kubeconfig=<file>` makes kubectl use that file instead of `~/.kube/config`). |
| `CLUSTER_ENDPOINT`, `CLUSTER_CA`, `CLUSTER_NAME`, `USER_NAME`, `SECRET_NAME`, `TOKEN`, `CSR` | Shell variables set by earlier commands in the same sequence. |
| `box-deployment-xxxxxxxxxx-yyyyy` | Pod name of the `box-deployment` Deployment. |
| `<path/to/.docker/config.json>` | Path to your Docker config file. |
| `$DOCKER_REGISTRY_SERVER`, `$DOCKER_USER`, `$DOCKER_PASSWORD`, `$DOCKER_EMAIL` | Your registry details. |
| `yourlogin/test` | Your private image. |

---

## 1. Normal user authentication: client certificate (p. 116–120)
**Prerequisite:** an API server started with `--client-ca-file=/etc/kubernetes/pki/ca.crt` (the kubeadm default).

### 1.1 User: create a private key and a CSR
The CSR is generated from a `csr.cnf` configuration file shown in the source (`CN = user`, `O = company`).

```bash
# Create a private key
openssl genrsa -out user.key 4096
openssl req -config ./csr.cnf -new -key user.key -nodes -out user.csr
```

### 1.2 Admin: submit, approve, and extract the certificate
Base64-encodes the CSR, writes a `CertificateSigningRequest` template, substitutes the CSR data with `envsubst` and applies it, approves the request, and extracts the signed certificate into `user.crt`.

```bash
# Write user CSR as base64 data
export CSR=$(cat user.csr | base64 | tr -d '\n')
# Create a template for the CertificateSigningRequest
cat > user-csr.yaml <<EOF
apiVersion: certificates.k8s.io/v1beta1
kind: CertificateSigningRequest
metadata:
  name: user-csr
spec:
  groups:
  - system:authenticated
  request: ${CSR}
  usages:
  - digital signature
  - key encipherment
  - server auth
  - client auth
EOF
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
```
**Expected result:** the CSR condition goes from `Pending` to `Approved,Issued`.

> ⚠️ **Review:** in the source, the line `user-csr` after each `kubectl get certificatesigningrequests.certificates.k8s.io` and the `| base64 --decode > user.crt` part of the last command are printed on separate lines with no `\`. They are joined here as single commands; confirm this is what you intend.

### 1.3 Admin: build the user's kubeconfig
A kubeconfig has three parts: the cluster (server and CA) written with `config set-cluster`, the user credentials with `config set-credentials`, and the context with `config set-context` / `use-context`. The cluster details are read from the admin's current kubeconfig.

```bash
CLUSTER_ENDPOINT=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.server}')
CLUSTER_CA=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')
echo -n $CLUSTER_CA | base64 -d > cluster.crt
CLUSTER_NAME=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].name}')
kubectl --kubeconfig=userconfig config set-cluster $CLUSTER_NAME \
   --server=$CLUSTER_ENDPOINT \
   --certificate-authority=cluster.crt --embed-certs
USER_NAME=user
kubectl --kubeconfig=userconfig config set-credentials $USER_NAME \
   --client-certificate=user.crt --embed-certs
kubectl --kubeconfig=userconfig config set-context default \
   --cluster=$CLUSTER_NAME \
   --user=$USER_NAME \
   --namespace=default
kubectl --kubeconfig=userconfig config use-context default
```

### 1.4 Admin: allow the user to read nodes
```bash
kubectl create clusterrole nodes-read \
   --verb=get,list,watch --resource=nodes
kubectl create clusterrolebinding user-nodes-read \
   --clusterrole=nodes-read --user=user
```

### 1.5 User: add the private key and test
The admin sends `userconfig` to the user, who adds their private key and tests access.

```bash
USER_NAME=user
kubectl --kubeconfig=userconfig config set-credentials $USER_NAME  \
   --client-key=user.key --embed-certs
kubectl --kubeconfig=userconfig get nodes
kubectl --kubeconfig=userconfig get pods
```
**Expected result:** nodes are listed. Listing Pods fails with `Forbidden`: only explicitly granted access is authorized.

---

## 2. Normal user authentication: HTTP basic auth (p. 121–124)
**Prerequisite:** the API server started with `--basic-auth-file=<file>`.

### 2.1 Create the password file and restart the API server
Writes the line `password,user,uid` to `/etc/kubernetes/pki/basic-auth` on the controller. Then add `--basic-auth-file=/etc/kubernetes/pki/basic-auth` to the `kube-apiserver` command in `/etc/kubernetes/manifests/kube-apiserver.yaml` and check that the API server restarted (its `AGE` resets).

```bash
echo mypassword,pmartin,pmartin | \
   sudo tee /etc/kubernetes/pki/basic-auth
sudo chmod 600 /etc/kubernetes/pki/basic-auth
kubectl get pods -n kube-system kube-apiserver-controller
```

### 2.2 Build the user's kubeconfig (username/password credentials)
```bash
CLUSTER_ENDPOINT=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.server}')
CLUSTER_CA=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')
echo -n $CLUSTER_CA | base64 -d > cluster.crt
CLUSTER_NAME=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].name}')
kubectl --kubeconfig=userconfig config set-cluster $CLUSTER_NAME \
   --server=$CLUSTER_ENDPOINT \
   --certificate-authority=cluster.crt --embed-certs
USER_NAME=pmartin
kubectl --kubeconfig=userconfig config set-credentials $USER_NAME \
   --username=pmartin --password=mypassword
kubectl --kubeconfig=userconfig config set-context default \
   --cluster=$CLUSTER_NAME \
   --user=$USER_NAME \
   --namespace=default
kubectl --kubeconfig=userconfig config use-context default
```

### 2.3 Authorize and test
```bash
kubectl create clusterrole nodes-read \
   --verb=get,list,watch --resource=nodes
kubectl create clusterrolebinding pmartin-nodes-read \
   --clusterrole=nodes-read --user=pmartin
kubectl --kubeconfig=userconfig get nodes
kubectl --kubeconfig=userconfig get pods
```
**Expected result:** nodes are listed; Pods are `Forbidden`.

> Note: `kubectl create clusterrole nodes-read` already appears in section 1.4. It is kept here because each authentication method is presented as a complete, standalone sequence; if the ClusterRole already exists, this command fails with `AlreadyExists`.

---

## 3. Normal user authentication: bearer token (p. 124–127)
**Prerequisite:** the API server started with `--token-auth-file=<file>`.

### 3.1 Create the token file and restart the API server
Writes the line `token,user,uid` to `/etc/kubernetes/pki/tokens`. Then add `--token-auth-file=/etc/kubernetes/pki/tokens` to `/etc/kubernetes/manifests/kube-apiserver.yaml` and check that the API server restarted.

```bash
echo 22C1192A24CE822DDB2CB578BBBD8,foobar,foobar | \
   sudo tee /etc/kubernetes/pki/tokens
sudo chmod 600 /etc/kubernetes/pki/tokens
kubectl get pods -n kube-system kube-apiserver-controller
```

### 3.2 Build the user's kubeconfig (token credentials)
```bash
CLUSTER_ENDPOINT=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.server}')
CLUSTER_CA=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')
echo -n $CLUSTER_CA | base64 -d > cluster.crt
CLUSTER_NAME=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].name}')
kubectl --kubeconfig=userconfig config set-cluster $CLUSTER_NAME \
   --server=$CLUSTER_ENDPOINT \
   --certificate-authority=cluster.crt --embed-certs
USER_NAME=foobar
kubectl --kubeconfig=userconfig config set-credentials $USER_NAME \
   --token=22C1192A24CE822DDB2CB578BBBD8
kubectl --kubeconfig=userconfig config set-context default \
   --cluster=$CLUSTER_NAME \
   --user=$USER_NAME \
   --namespace=default
kubectl --kubeconfig=userconfig config use-context default
```

### 3.3 Authorize and test
```bash
kubectl create clusterrole nodes-read \
   --verb=get,list,watch --resource=nodes
kubectl create clusterrolebinding foobar-nodes-read \
   --clusterrole=nodes-read --user=foobar
kubectl --kubeconfig=userconfig get nodes
kubectl --kubeconfig=userconfig get pods
```
**Expected result:** nodes are listed; Pods are `Forbidden`.

---

## 4. Service account authentication (p. 127–131)
Service accounts are managed by the Kubernetes API and authenticate with JSON Web Tokens. When a service account is created, the Token controller creates a Secret holding the API server's CA, a signed token, and the namespace. That Secret is mounted into Pods that use the account, under `/var/run/secrets/kubernetes.io/serviceaccount/`.

### 4.1 Create a service account and grant it node read access
```bash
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
```

> 🚩 **Flagged for review `[unclear in PDF]`:** the last command is printed over two lines **without** a `\` line continuation. Run as shown, the shell treats the second line as a separate (invalid) command. The command is kept exactly as in the source.

### 4.2 Test from inside a Pod
Runs a `bitnami/kubectl` Pod with the `kubectl` service account and opens a shell in it. The remaining commands run **inside the container**.

```bash
# Execute kubectl container with kubectl service account
kubectl run kubectl \
   --image=bitnami/kubectl:latest \
   --serviceaccount=kubectl \
   --command sh -- -c "sleep $((10**10))"
# Connect into the kubectl container
kubectl exec -it kubectl bash
# Get nodes
kubectl get nodes
# Try to get pods
kubectl get pods
# Show the mounted files from service account secret
ls /var/run/secrets/kubernetes.io/serviceaccount/
```
**Expected result:** nodes are listed; Pods are `Forbidden` for `system:serviceaccount:default:kubectl`; the mounted directory contains `ca.crt namespace token`.

### 4.3 Use the service account token from outside the cluster
Builds a kubeconfig (`saconfig`) that uses the service account's token, so you can use it from your dev machine.

```bash
CLUSTER_ENDPOINT=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.server}')
CLUSTER_CA=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')
echo -n $CLUSTER_CA | base64 -d > cluster.crt
CLUSTER_NAME=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].name}')
kubectl --kubeconfig=saconfig config set-cluster $CLUSTER_NAME \
   --server=$CLUSTER_ENDPOINT \
   --certificate-authority=cluster.crt --embed-certs
USER_NAME=kubectl
SECRET_NAME=$(kubectl get sa kubectl -o jsonpath='{.secrets[0].name}')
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
```
**Expected result:** nodes are listed; Pods are `Forbidden`.

---

## 5. Authorization (p. 131–142)
Authorization is evaluated per request by modules (ABAC, RBAC, Webhook, Node, AlwaysDeny, AlwaysAllow), selected with the API server's `--authorization-mode` flag (`Node,RBAC` by default with kubeadm). The first module that allows or denies a request decides; if none has an opinion, the request is denied.

### 5.1 List resources, API groups, and verbs
Lists every resource with its API group, its supported verbs, and whether it is namespaced.
```bash
kubectl api-resources -o wide
```

### 5.2 RBAC example: `role-read`
A **Role** that allows `get` and `list` on all resources in the `default` namespace, bound to the user `user` (the declarative YAML is in the source). Then: requests that are authorized, requests that are denied, and cleanup. The trailing comments are the source's explanations.

```bash
kubectl create role role-read --verb=get,list --resource="*.*"
kubectl create rolebinding role-read --role=role-read --user=user
export KUBECONFIG=userconfig
kubectl get pods kubectl # get core/pods
kubectl get pods # list core/pods
kubectl get deployments # list extensions/deployments
export KUBECONFIG=userconfig
kubectl get namespaces # namespaces are cluster-scope
kubectl delete pods kubectl # delete not in verbs
kubectl get pods -n kube-system # not in default namespace
unset KUBECONFIG
kubectl delete rolebinding role-read
kubectl delete role role-read
```
The source repeats `export KUBECONFIG=userconfig` to introduce the "not authorized" group. It is kept to preserve that sequence.

### 5.3 RBAC example: `role-create-pod`
A Role that only allows `create` on Pods in the `default` namespace.

```bash
kubectl create role role-create-pod --resource=pods --verb=create
kubectl create rolebinding role-create-pod --role=role-create-pod  --user=user
export KUBECONFIG=userconfig
kubectl run nginx --image=nginx # create core/pods
export KUBECONFIG=userconfig
kubectl get pods # list verb
kubectl get pods nginx # get verb
kubectl create deployment nginx --image=nginx # extensions/deployments
kubectl run nginx --image=nginx -n other # other namespace
unset KUBECONFIG
kubectl delete rolebinding role-create-pod
kubectl delete role role-create-pod
```
**Expected result:** only `kubectl run nginx` (in `default`) is authorized; the next four commands are denied.

### 5.4 RBAC example: `cluster-role-read`
A **ClusterRole** bound with a **ClusterRoleBinding** that allows `get` and `list` on all resources, in every namespace and across all namespaces, including non-namespaced resources such as nodes.

```bash
kubectl create clusterrole cluster-role-read --resource="*.*" --verb=get,list
kubectl create clusterrolebinding cluster-role-read --clusterrole=cluster-role-read --user=user
export KUBECONFIG=userconfig
kubectl get pods kubectl # get core/pods
kubectl get pods # list core/pods
kubectl get pods -n kube-system # list core/pods in other namespace
kubectl get pods -A # list core/pods across all namespaces
kubectl get deployments # list extensions/deployments
kubectl get nodes # list (non-namespaced) nodes
export KUBECONFIG=userconfig
kubectl delete pods kubectl # delete not in verbs
unset KUBECONFIG
kubectl delete rolebinding cluster-role-read
kubectl delete role cluster-role-read
```

> ⚠️ **Review:** the cleanup commands delete a **`rolebinding`** and a **`role`** named `cluster-role-read`, but this example created a **`clusterrolebinding`** and a **`clusterrole`**. As written in the source, they would not find those objects. Kept unchanged.

---

## 6. Security contexts (p. 143–147)
Security contexts can be set for the whole Pod (`PodSecurityContext`) or per container (`SecurityContext`). If a field is set at both levels, the container value wins.

### 6.1 Users and groups (Pod level)
**Prerequisite:** the source's `box` Deployment with `runAsNonRoot: true`, `runAsUser: 1000`, `runAsGroup: 1001`, `supplementalGroups: [1002, 1003]`. Run these commands **inside the container** to check the process and file ownership.

```bash
ps -o pid,user,group,comm
ls -l /tmp/ready
id
```
**Expected result:** processes run as user `1000`, group `1001`; `/tmp/ready` is owned by `1000:1001`; `id` prints `uid=1000 gid=1001 groups=1002,1003`.

> ⚠️ **Review:** the source manifest's container command is `sh`, `c`, ... (p. 144). That is probably meant to be `-c`; check it before applying.

### 6.2 Sysctls
Inside a container, setting a kernel parameter fails with a `Read-only file system` error. Instead, set it in the Pod spec under `securityContext.sysctls`. Only safe sysctls are allowed by default; to allow others, start the kubelet with `--allowed-unsafe-sysctls`.

```bash
sysctl -w kernel.shm_rmid_forced=1
```
```bash
kubelet --allowed-unsafe-sysctls 'comma-separated list of sysctls'
```
`'comma-separated list of sysctls'` is a **placeholder** for your list of sysctl names.

---

## 7. Network policies (p. 147–152)
By default, traffic between Pods is unrestricted. A `NetworkPolicy` (fields `podSelector`, `policyTypes`, `ingress`, `egress`) limits it.

**Prerequisite:** the source's three Deployments (`box-deployment` with busybox, `httpd-deployment`, `nginx-deployment`) and the two Services `httpd-service` and `nginx-service`.

### 7.1 Before any policy: both servers are reachable
Open a shell in the box Pod, then call both Services **from inside the container**:
```bash
kubectl exec -it box-deployment-xxxxxxxxxx-yyyyy sh
wget -q http://httpd-service -O -
wget -q http://nginx-service -O -
```
**Expected result:** the Apache and nginx responses.

### 7.2 After the deny-all-ingress policy (`netpol`)
After applying the `netpol` NetworkPolicy (`podSelector: {}`, `policyTypes: [Ingress]`), run the same checks:
```bash
kubectl exec -it box-deployment-xxxxxxxxxx-yyyyy sh
wget -q http://httpd-service -O -
wget -q http://nginx-service -O -
```
**Expected result:** no reply from either server. A second policy in the source, `netpol2`, then allows traffic to port 80 of the `app: nginx` Pods from the `app: box` Pods.

---

## 8. Private Docker registries (p. 152–156)

### 8.1 Create a registry Secret
If you can log in to the registry with `docker login`, you have a `~/.docker/config.json` file and can create a Secret from it:
```bash
docker login
kubectl create secret generic regcred \
    --from-file=.dockerconfigjson=<path/to/.docker/config.json> \
    --type=kubernetes.io/dockerconfigjson
```
Or create the Secret from the login details:
```bash
kubectl create secret docker-registry regcred \
   --docker-server=$DOCKER_REGISTRY_SERVER \
   --docker-username=$DOCKER_USER \
   --docker-password=$DOCKER_PASSWORD \
   --docker-email=$DOCKER_EMAIL
```
Reference the Secret from the Pod spec with `imagePullSecrets` (the source's `box.yaml`).

### 8.2 A downloaded image can be used by any Pod on that node
Deploys `box.yaml` (with `imagePullSecrets`) and checks which node pulled the image. Then it redeploys **without** `imagePullSecrets`, with 2 replicas and `imagePullPolicy: IfNotPresent`.

```bash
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
```
**Expected result:** the Pod on `worker-0` (where the image was already pulled) is `Running`; the Pod on `worker-1` is in `ErrImagePull`.

### 8.3 Pre-pull the image on a node
Log in to the registry on `worker-1` and pull the image by hand. Then, back on your computer, the Pod on `worker-1` starts.
```bash
gcloud compute ssh worker-1
sudo docker login
docker pull yourlogin/test
kubectl get pods -o wide
```

> ⚠️ **Review:** the source logs in with `sudo docker login` but pulls with `docker pull` (no `sudo`). Kept unchanged.

### 8.4 Give registry credentials to kubelet
Copies the Docker credentials created at login into a directory kubelet reads, so kubelet can pull images with them, then restarts kubelet.
```bash
gcloud compute ssh worker-1
cp $HOME/.docker/config.json /var/lib/kubelet/
sudo systemctl kubelet restart
```

> ⚠️ **Review:** `sudo systemctl kubelet restart` has the unit name and the action in the wrong order (the usual systemctl syntax is `systemctl <action> <unit>`). Also, `cp` into `/var/lib/kubelet/` is run without `sudo`. Both are kept exactly as in the source.
