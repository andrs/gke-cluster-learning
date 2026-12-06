# Kubernetes CKA Exam Preparation — Command Examples

Hands-on command examples for preparing the CKA (Certified Kubernetes Administrator) exam, grouped by chapter and topic.
Terminal prompts (`$`, `#`) are removed. Shell comments and heredocs are kept. Terminal output is omitted.
Commands that look unclear or incomplete are marked `[unclear in original]`.

---

## Chapter 01 — Creating a Cluster with kubeadm

### Log in and set region, zone, and project
```bash
gcloud auth login
gcloud config set compute/region us-west1
gcloud config set compute/zone us-west1-c
```

### Set project, create VPC, subnet, and firewall rules
```bash
gcloud config set project my-project
gcloud compute networks create kubernetes-cluster --subnet-mode custom
gcloud compute networks subnets create kubernetes \
  --network kubernetes-cluster \
  --range 10.240.0.0/24
gcloud compute firewall-rules create \
  kubernetes-cluster-allow-internal \
  --allow tcp,udp,icmp \
  --network kubernetes-cluster \
  --source-ranges 10.240.0.0/24,10.244.0.0/16
gcloud compute firewall-rules create \
  kubernetes-cluster-allow-external \
  --allow tcp:22,tcp:6443,icmp \
  --network kubernetes-cluster \
  --source-ranges 0.0.0.0/0
```

### Reserve a public IP and create the controller VM
```bash
gcloud compute addresses create kubernetes-controller \
  --region $(gcloud config get-value compute/region)
PUBLIC_IP=$(gcloud compute addresses describe kubernetes-controller \
    --region $(gcloud config get-value compute/region) \
    --format 'value(address)')
gcloud compute instances create controller \
    --async \
    --boot-disk-size 200GB \
    --can-ip-forward \
    --image-family ubuntu-1804-lts \
    --image-project ubuntu-os-cloud \
    --machine-type n1-standard-1 \
    --private-network-ip 10.240.0.10 \
    --scopes compute-rw,storage-ro,service-management,service-control, logging-write, monitoring \
    --subnet kubernetes \
    --address $PUBLIC_IP
```

### Create the worker VMs
```bash
for i in 0 1; do \
  gcloud compute instances create worker-${i} \
    --async \
    --boot-disk-size 200GB \
    --can-ip-forward \
    --image-family ubuntu-1804-lts \
    --image-project ubuntu-os-cloud \
    --machine-type n1-standard-1 \
    --private-network-ip 10.240.0.2${i} \
    -- scopes compute-rw,storage-ro,service-management,service-control,logging-write, monitoring \
    --subnet kubernetes; \
done
```

### Install Docker on the hosts: connect and install prerequisites
```bash
gcloud compute ssh controller
# Install packages to allow apt to use a repository over HTTPS
sudo apt-get update && sudo apt-get install -y \
   apt-transport-https ca-certificates curl software-properties-common
```

### Install Docker on the hosts: repository, packages, daemon setup
```bash
# Add Docker's official GPG key
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo apt-key add -
# Add Docker apt repository
sudo add-apt-repository \
  "deb [arch=amd64] https://download.docker.com/linux/ubuntu \
  $(lsb_release -cs) \
  stable"
# List available versions of Docker
apt-cache madison docker-ce
# Install Docker CE, for example version 5:19.03.12~3-0
sudo apt-get update && sudo apt-get install -y \
  docker-ce=5:19.03.12~3-0~ubuntu-bionic \
  docker-ce-cli=5:19.03.12~3-0~ubuntu-bionic
sudo apt-mark hold containerd.io docker-ce docker-ce-cli
# Setup daemon
cat <<EOF | sudo tee /etc/docker/daemon.json
{
  "exec-opts": ["native.cgroupdriver=systemd"],
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "100m"
  },
  "storage-driver": "overlay2"
}
EOF
sudo mkdir -p /etc/systemd/system/docker.service.d
```

### Restart Docker, then install kubeadm, kubelet, and kubectl
```bash
# Restart docker
sudo systemctl daemon-reload
sudo systemctl restart docker
sudo systemctl enable docker
gcloud compute ssh controller
# Add GPG key (latest minor release: v1.37)
sudo mkdir -p -m 755 /etc/apt/keyrings
curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.37/deb/Release.key | sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
# Add Kubernetes apt repository
cat <<EOF | sudo tee /etc/apt/sources.list.d/kubernetes.list
deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.37/deb/ /
EOF
# Get Kubernetes apt repository data
sudo apt-get update
# List available versions of kubeadm
apt-cache madison kubeadm
# Install the latest version available in the repository
sudo apt-get install -y kubelet kubeadm kubectl
sudo apt-mark hold kubelet kubeadm kubectl
```

### Initialize the control plane node
```bash
gcloud config set compute/zone us-west1-c # or your selected zone
KUBERNETES_PUBLIC_ADDRESS=$(gcloud compute instances describe controller \
  --zone $(gcloud config get-value compute/zone) \
  --format='get(networkInterfaces[0].accessConfigs[0].natIP)')
sudo kubeadm init \
  --pod-network-cidr=10.244.0.0/16 \
  --ignore-preflight-errors=NumCPU \
  --apiserver-cert-extra-sans=$KUBERNETES_PUBLIC_ADDRESS
```

### Save the admin kubeconfig
```bash
mkdir -p $HOME/.kube
sudo cp -i /etc/kubernetes/admin.conf $HOME/.kube/config
sudo chown $(id -u):$(id -g) $HOME/.kube/config
kubectl get nodes
```

### Install the Calico Pod network add-on
```bash
kubectl apply -f https://docs.projectcalico.org/manifests/calico.yaml
kubectl get pods -A
kubectl get nodes
```

### Join the workers
```bash
sudo kubeadm join 10.240.0.10:6443 --token <token> \
  --discovery-token-ca-cert-hash sha256:<hash>
kubeadm token list
```

### Create a new token and compute the CA certificate hash
```bash
kubeadm token create
openssl x509 -pubkey -in /etc/kubernetes/pki/ca.crt | \
   openssl rsa -pubin -outform der 2>/dev/null | \
   openssl dgst -sha256 -hex | sed 's/^.* //'
```

---

## Chapter 02 — Control Plane Components

### Explore the control plane services
```bash
systemctl status kubelet
journalctl -u kubelet
kubectl get pods -n kube-system
kubectl describe pods -n kube-system etcd-controller
kubectl logs -n kube-system etcd-controller
```

### Static Pod manifests on the controller
```bash
gcloud compute ssh controller
ls /etc/kubernetes/manifests/
```

---

## Chapter 03 — Accessing the Cluster

### Install kubectl on Linux
```bash
curl -LO https://dl.k8s.io/release/v1.36.6/bin/linux/amd64/kubectl
chmod +x ./kubectl
sudo mv ./kubectl /usr/local/bin/kubectl
# Test it is working correctly
kubectl version --client
```

### Install kubectl on macOS
```bash
curl -LO https://dl.k8s.io/release/v1.36.6/bin/darwin/amd64/kubectl
chmod +x ./kubectl
sudo mv ./kubectl /usr/local/bin/kubectl
# Test it is working correctly
kubectl version --client
```

### Install kubectl on Windows
```bash
curl -LO https://dl.k8s.io/release/v1.36.6/bin/windows/amd64/kubectl.exe
# Move the binary into your PATH,
kubectl version --client
```

### Get the kubeconfig and update the cluster IP
```bash
gcloud compute scp controller:~/.kube/config kubeconfig
KUBERNETES_PUBLIC_ADDRESS=$(gcloud compute instances describe controller \
  --zone $(gcloud config get-value compute/zone) \
  --format='get(networkInterfaces[0].accessConfigs[0].natIP)')
sed -i "s/10.240.0.10/$KUBERNETES_PUBLIC_ADDRESS/" kubeconfig
```

### Install the kubeconfig as the default file
```bash
mv -i kubeconfig $HOME/.kube/config
```

### Rename, merge, and switch context
```bash
sed -i 's/kubernetes/cka/' kubeconfig
KUBECONFIG=$HOME/.kube/config:kubeconfig \
  kubectl config view --merge --flatten > config \
  && mv config $HOME/.kube/config
kubectl config use-context cka-admin@kubernetes
```

---

## Chapter 04 — Kubernetes Resources

### Namespaces
```bash
kubectl create namespace my-ns
kubectl config set-context \
   --current --namespace=my-ns
```

### Labels and selectors
```bash
kubectl get pods -l app=nginx -A
```

### Annotations
```bash
kubectl annotate deployments.apps nginx \
   mytool/mem-size=1G
```

---

## Chapter 05 — The Workloads

### Run a Pod imperatively and generate its YAML template
```bash
kubectl run nginx --image=nginx
kubectl run nginx --image=nginx --dry-run=client -o yaml
```

### Create the Pod from a template
```bash
kubectl apply -f simple.yaml
```

### Update and rollback: create a Deployment
```bash
kubectl create deployment nginx --image=nginx:1.10
```

### Update and rollback: rollout status, history, set image, --record
```bash
kubectl rollout status deployment nginx
kubectl rollout history deployment nginx
kubectl set image deployment nginx nginx=nginx:1.11
kubectl rollout history deployment nginx
kubectl set image deployment nginx nginx=nginx:1.12 --record
kubectl rollout history deployment nginx
```

### Update and rollback: change-cause annotation and edit
```bash
kubectl set image deployment nginx nginx=nginx:1.13
kubectl annotate deployment nginx \
  kubernetes.io/change-cause="update to revision 1.13" \
  --record=false --overwrite=true
kubectl rollout history deployment nginx
kubectl edit deployment nginx
```

### Update and rollback: verify, annotate, undo
```bash
kubectl describe pod -l app=nginx
kubectl annotate deployment nginx \
  kubernetes.io/change-cause="add FOO environment variable" \
  --record=false --overwrite=true
kubectl rollout history deployment nginx
kubectl rollout undo deployment nginx
kubectl rollout history deployment nginx
```

### Update and rollback: undo to a specific revision, list ReplicaSets
```bash
kubectl rollout undo deployment nginx --to-revision=3
kubectl rollout history deployment nginx
kubectl get replicaset
```

### Job controller: run one Pod to completion
```bash
kubectl get pods
kubectl get jobs
kubectl get jobs a-job -o yaml
```

### Job controller: failing job
```bash
kubectl get pods
kubectl get jobs a-job-failing -o yaml
```

### Job controller: several Pods until one completes
```bash
kubectl apply -f job-parallel.yaml && kubectl get pods -w
```

### Job controller: several Pods until several complete
```bash
kubectl apply -f job-parallel.yaml && kubectl get pods -w
```

---

## Chapter 06 — Configuring Applications

### Environment variables: imperative form
```bash
kubectl run nginx --image=nginx \
  --env VAR1=value1 \
  --env VAR2=value2
kubectl create deployment nginx --image=nginx
kubectl set env deployment nginx \
  --env VAR1=value1 \
  --env VAR2=value2
```

### Specific values from ConfigMaps and Secrets: imperative form
```bash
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
```

### All values from ConfigMaps and Secrets: imperative form
```bash
kubectl create configmap vars \
  --from-literal=var1=value1 \
  --from-literal=var2=value2
```

### All values from ConfigMaps and Secrets: imperative form, continued
```bash
kubectl create secret generic passwords \
  --from-literal=pass1=foo
kubectl create deployment nginx --image=nginx
kubectl set env deployment nginx \
  --from=configmap/vars
kubectl set env deployment nginx \
  --from=secret/passwords
```

### Values from Pod fields: inspect environment
```bash
kubectl exec -it nginx-xxxxxxxxxx-yyyyy bash -- -c "env | grep POD_"
```

### Configuration file from ConfigMap: imperative form
```bash
cat > nginx.conf <<EOF
server {
    location / {
        root /data/www;
    }
    location /images/ {
        root /data;
    }
}
EOF
kubectl create configmap config --from-file=nginx.conf
```

### Configuration file from Secret: imperative form
```bash
kubectl create secret generic passwords \
  --from-literal=password=foobar
```

### Configuration file from Pod fields: list mounted files
```bash
kubectl exec nginx-xxxxxxxxxx-yyyyy bash -- -c \
  'for i in /pod/metadata/*; do echo $i; cat -n $i; echo ; done'
```

### Configuration file from container resources fields: list mounted files
```bash
kubectl exec nginx-85d7c97f64-9knh9 bash -- -c \
  'for i in /resources/*/*; do echo $i; cat -n $i; echo ; done'
```

### Configuration file from different sources: list mounted files
```bash
kubectl exec nginx-7d797b5788-xzw79 bash -- -c \
  'for i in /config/*/*; do echo $i; cat -n $i; echo ; done'
```

---

## Chapter 07 — Scaling an Application

### Manual scaling
```bash
kubectl create deployment nginx --image=nginx
kubectl scale deployment nginx --replicas=4
```

### Auto-scaling: install the Metrics Server
```bash
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.3.7/components.yaml
```

### Auto-scaling: configure and check the Metrics Server
```bash
kubectl edit deployment metrics-server -n kube-system
kubectl get apiservice v1beta1.metrics.k8s.io -o yaml
kubectl top nodes
```

### Auto-scaling: create a Deployment with a CPU request and an HPA
```bash
kubectl create deployment nginx --image=nginx
kubectl set resources --requests=cpu=0.05 deployment/nginx
kubectl autoscale deployment nginx \
--min=1 --max=4 --cpu-percent=5
```

### Auto-scaling: generate load and watch scaling
```bash
kubectl get pods
kubectl port-forward pod/nginx-xxxxxxxxxx-yyyyy 8084:80
```
Run in another terminal:
```bash
while : ; do curl http://localhost:8084; done
```
Then follow CPU usage and scaling:
```bash
kubectl top pods
kubectl get hpa nginx
kubectl get pods
```

### Auto-scaling: watch scale-down and HPA events
```bash
kubectl get hpa nginx -w
kubectl describe hpa nginx
```

---

## Chapter 08 — Application Self-Healing

### Pod without a controller: drain the node
```bash
kubectl run nginx --image=nginx
kubectl get pods -o wide
kubectl drain worker-0 --force
```

### Pod without a controller: check and uncordon
```bash
kubectl get pods
kubectl uncordon worker-0
```

### Controller to the rescue: Deployment survives a drain
```bash
kubectl create deployment nginx --image=nginx
kubectl get pods -o wide
kubectl drain worker-0
```

### Controller to the rescue: Pod recreated on another node
```bash
kubectl get pods -o wide
```

### HTTP request liveness probe: Pod events
```bash
kubectl describe pod nginx
```

### Command liveness probe: Pod events
```bash
kubectl describe pod postgres
```

### TCP connection liveness probe: Pod events
```bash
kubectl describe pod postgres
```

---

## Chapter 09 — Scheduling Pods

### Add labels to nodes
```bash
kubectl label node worker-0 disk=ssd
kubectl label node worker-1 disk=ssd
kubectl label node worker-2 disk=hdd
kubectl label node worker-3 disk=hdd
kubectl label node worker-0 compute=gpu
kubectl label node worker-2 compute=gpu
```

### Static Pods: access the kubelet configuration through the API
```bash
kubectl proxy
```
Run in another terminal:
```bash
curl "http://localhost:8001/api/v1/nodes/worker-0/proxy/configz" \
  | python -m json.tool
```

### Static Pods: create, list, and delete a static Pod
```bash
gcloud compute ssh worker-0
cat <<EOF | sudo tee /etc/kubernetes/manifests/nginx.yaml
apiVersion: v1
kind: Pod
metadata:
  name: nginx
spec:
  containers:
  - image: nginx
    name: nginx
EOF
kubectl get pods
kubectl delete pod nginx-worker-0
kubectl get pods
```

### Static Pods: remove the manifest
```bash
gcloud compute ssh worker-0
sudo rm /etc/kubernetes/manifests/nginx.yaml
```

### Resource requests: imperative form
```bash
kubectl create deployment nginx --image=nginx
kubectl set resources deployment nginx \
  --requests=cpu=0.1,memory=1Gi
```

### Running multiple schedulers: check the custom scheduler
```bash
kubectl logs scheduler-round-robin-xxxxxxxxxx-yyyyy -f
```

### Running multiple schedulers: check Pod placement and events
```bash
kubectl get pods -o wide
kubectl describe pod nginx-xxxxxxxxxx-yyyyy
```

### Examine scheduler events
```bash
kubectl get events | grep Scheduled
```

---

## Chapter 10 — Discovery and Load Balancing

### Services: imperative form
```bash
kubectl create deployment nginx --image=nginx
kubectl expose deployment nginx --port 80
```

### Services: list Services and test from another Pod
```bash
kubectl get services
kubectl run \
  --image=busybox box \
   sh -- -c 'sleep $((10**10))'
kubectl exec -it box sh
```
Inside the `box` container:
```bash
wget http://webapp -q -O -
exit
```

### Endpoints
```bash
kubectl get endpoints nginx
kubectl get endpoints nginx -o yaml
```

### ClusterIP: examine resolv.conf in a container
```bash
kubectl exec -it box cat /etc/resolv.conf
```

### Install the nginx Ingress controller
```bash
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v0.34.1/deploy/static/provider/baremetal/deploy.yaml
kubectl get services -n ingress-nginx
HTTP_PORT=32351
HTTPS_PORT=31296
```

### Ingress controller: firewall rule, worker IP, connectivity test
```bash
gcloud compute firewall-rules create \
  kubernetes-cluster-allow-external-ingress \
  --allow tcp:$HTTP_PORT,tcp:$HTTPS_PORT \
  --network kubernetes-cluster \
  --source-ranges 0.0.0.0/0
WORKER_IP=$(gcloud compute instances describe worker-0 \
  --zone $(gcloud config get-value compute/zone) \
  --format='get(networkInterfaces[0].accessConfigs[0].natIP)')
curl http://$WORKER_IP:$HTTP_PORT
curl -k https://$WORKER_IP:$HTTPS_PORT
```

### Accessing applications: single-backend Ingress
```bash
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
curl http://$WORKER_IP:$HTTP_PORT/
```

### Accessing applications: host-based multiplexing Ingress
```bash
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
```

### Accessing applications: test by hostname
```bash
curl -H 'Host: echo.com' http://$WORKER_IP:$HTTP_PORT/
curl -H 'Host: webapp.com' http://$WORKER_IP:$HTTP_PORT/
curl -k -v -H 'Host: webapp.com' https://$WORKER_IP:$HTTPS_PORT/
```

### HTTPS and Ingress: generate a certificate and create a TLS secret
```bash
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -out echo-ingress-tls.crt \
    -keyout echo-ingress-tls.key \
    -subj "/CN=echo.com/O=echo-ingress-tls"
kubectl create secret tls echo-ingress-tls \
    --key echo-ingress-tls.key \
    --cert echo-ingress-tls.crt
```

### HTTPS and Ingress: verify certificates per host
```bash
curl -k -v --resolve echo.com:$HTTPS_PORT:$WORKER_IP https://echo.com:$HTTPS_PORT/
curl -k -v --resolve webapp.com:$HTTPS_PORT:$WORKER_IP https://webapp.com:$HTTPS_PORT
```

---

## Chapter 11 — Security

### Client certificate authentication: create a private key
```bash
# Create a private key
openssl genrsa -out user.key 4096
```

### Client certificate authentication: create the CSR and submit it
```bash
openssl req -config ./csr.cnf -new -key user.key -nodes -out user.csr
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
```

### Client certificate authentication: approve and extract the certificate
```bash
# Verify CSR resource is created
kubectl get certificatesigningrequests.certificates.k8s.io user-csr
# Approve the certificate
kubectl certificate approve user-csr
# Verify CSR is approved ans issued
kubectl get certificatesigningrequests.certificates.k8s.io user-csr
# Extract the issued certificate
kubectl get csr user-csr -o jsonpath='{.status.certificate}' | base64 --decode > user.crt
```

### Client certificate authentication: build the user kubeconfig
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

### Client certificate authentication: authorize, add private key, test
```bash
kubectl create clusterrole nodes-read \
   --verb=get,list,watch --resource=nodes
kubectl create clusterrolebinding user-nodes-read \
   --clusterrole=nodes-read --user=user
USER_NAME=user
kubectl --kubeconfig=userconfig config set-credentials $USER_NAME  \
   --client-key=user.key --embed-certs
kubectl --kubeconfig=userconfig get nodes
kubectl --kubeconfig=userconfig get pods
```

### HTTP basic auth: create the password file and check the API server
```bash
echo mypassword,cka-user,cka-user | \
   sudo tee /etc/kubernetes/pki/basic-auth
sudo chmod 600 /etc/kubernetes/pki/basic-auth
kubectl get pods -n kube-system kube-apiserver-controller
```

### HTTP basic auth: build the user kubeconfig
```bash
CLUSTER_ENDPOINT=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.server}')
CLUSTER_CA=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')
echo -n $CLUSTER_CA | base64 -d > cluster.crt
CLUSTER_NAME=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].name}')
kubectl --kubeconfig=userconfig config set-cluster $CLUSTER_NAME \
   --server=$CLUSTER_ENDPOINT \
   --certificate-authority=cluster.crt --embed-certs
USER_NAME=cka-user
kubectl --kubeconfig=userconfig config set-credentials $USER_NAME \
   --username=cka-user --password=mypassword
```

### HTTP basic auth: context, authorization, and test
```bash
kubectl --kubeconfig=userconfig config set-context default \
   --cluster=$CLUSTER_NAME \
   --user=$USER_NAME \
   --namespace=default
kubectl --kubeconfig=userconfig config use-context default
kubectl create clusterrole nodes-read \
   --verb=get,list,watch --resource=nodes
kubectl create clusterrolebinding cka-user-nodes-read \
   --clusterrole=nodes-read --user=cka-user
kubectl --kubeconfig=userconfig get nodes
```

### HTTP basic auth: test Pod access; bearer token: create the token file
```bash
kubectl --kubeconfig=userconfig get pods
echo 22C1192A24CE822DDB2CB578BBBD8,foobar,foobar | \
   sudo tee /etc/kubernetes/pki/tokens
sudo chmod 600 /etc/kubernetes/pki/tokens
```

### Bearer token authentication: check the API server and build the kubeconfig
```bash
kubectl get pods -n kube-system kube-apiserver-controller
CLUSTER_ENDPOINT=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.server}')
CLUSTER_CA=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')
echo -n $CLUSTER_CA | base64 -d > cluster.crt
CLUSTER_NAME=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].name}')
kubectl --kubeconfig=userconfig config set-cluster $CLUSTER_NAME \
   --server=$CLUSTER_ENDPOINT \
   --certificate-authority=cluster.crt --embed-certs
```

### Bearer token authentication: credentials, context, authorization
```bash
USER_NAME=foobar
kubectl --kubeconfig=userconfig config set-credentials $USER_NAME \
   --token=22C1192A24CE822DDB2CB578BBBD8
kubectl --kubeconfig=userconfig config set-context default \
   --cluster=$CLUSTER_NAME \
   --user=$USER_NAME \
   --namespace=default
kubectl --kubeconfig=userconfig config use-context default
kubectl create clusterrole nodes-read \
   --verb=get,list,watch --resource=nodes
kubectl create clusterrolebinding foobar-nodes-read \
   --clusterrole=nodes-read --user=foobar
```

### Bearer token authentication: test
```bash
kubectl --kubeconfig=userconfig get nodes
kubectl --kubeconfig=userconfig get pods
```

### Service account authentication: create the account and bind a role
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
`[unclear in original]`: the last command has no line-continuation `\` before its second line.

### Service account authentication: test from inside a Pod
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

### Service account outside the cluster: cluster endpoint
```bash
CLUSTER_ENDPOINT=$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.server}')
```

### Service account outside the cluster: build the kubeconfig
```bash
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
```

### Service account outside the cluster: test
```bash
# List the nodes
kubectl --kubeconfig=saconfig get nodes
# Try to list the pods
kubectl --kubeconfig=saconfig get pods
```

### Anatomy of an API server request: list resources and verbs
```bash
kubectl api-resources -o wide
```

### RBAC example role-read: imperative creation and authorized requests
```bash
kubectl create role role-read --verb=get,list --resource="*.*"
kubectl create rolebinding role-read --role=role-read --user=user
export KUBECONFIG=userconfig
kubectl get pods kubectl # get core/pods
kubectl get pods # list core/pods
kubectl get deployments # list extensions/deployments
export KUBECONFIG=userconfig
kubectl get namespaces # namespaces are cluster-scope
```

### RBAC example role-read: denied requests and cleanup
```bash
kubectl delete pods kubectl # delete not in verbs
kubectl get pods -n kube-system # not in default namespace
unset KUBECONFIG
kubectl delete rolebinding role-read
kubectl delete role role-read
```

### RBAC example role-create-pod: imperative creation, requests, cleanup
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
```

### RBAC example role-create-pod: delete the role
```bash
kubectl delete role role-create-pod
```

### RBAC example cluster-role-read: imperative creation, requests, cleanup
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

### Security contexts, Pod level: check users and groups inside the container
```bash
ps -o pid,user,group,comm
```

### Security contexts, Pod level: created files and identity
```bash
ls -l /tmp/ready
id
```

### Sysctls: setting a kernel parameter from inside a container
```bash
sysctl -w kernel.shm_rmid_forced=1
```

### Sysctls: allow unsafe sysctls on the kubelet
```bash
kubelet --allowed-unsafe-sysctls 'comma-separated list of sysctls'
```

### Network policies: test access from the box Pod
```bash
kubectl exec -it box-deployment-xxxxxxxxxx-yyyyy sh
wget -q http://httpd-service -O -
wget -q http://nginx-service -O -
```

### Network policies: test access after denying all ingress
```bash
kubectl exec -it box-deployment-xxxxxxxxxx-yyyyy sh
wget -q http://httpd-service -O -
wget -q http://nginx-service -O -
```

### Private registries: log in to the registry
```bash
docker login
```

### Private registries: Secret from a Docker config file
```bash
kubectl create secret generic regcred \
    --from-file=.dockerconfigjson=<path/to/.docker/config.json> \
    --type=kubernetes.io/dockerconfigjson
```

### Private registries: Secret from login information
```bash
kubectl create secret docker-registry regcred \
   --docker-server=$DOCKER_REGISTRY_SERVER \
   --docker-username=$DOCKER_USER \
   --docker-password=$DOCKER_PASSWORD \
   --docker-email=$DOCKER_EMAIL
```

### Private registries: image reuse across Pods on the same node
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
```

### Private registries: check Pods; pre-pull images on a node
```bash
kubectl get pods -o wide
gcloud compute ssh worker-1
sudo docker login
docker pull yourlogin/test
```

### Private registries: check Pods; give credentials to kubelet
```bash
kubectl get pods -o wide
gcloud compute ssh worker-1
cp $HOME/.docker/config.json /var/lib/kubelet/
sudo systemctl kubelet restart
```

---

## Chapter 12 — Persistent Volumes

### Create an NFS volume (Filestore) and install NFS drivers on workers
```bash
gcloud filestore instances create nfs-server \
   --project=$(gcloud config get-value project) \
   --zone=$(gcloud config get-value compute/zone) \
   --tier=STANDARD \
   --file-share=name="vol1",capacity=1TB \
   --network=name="kubernetes-cluster"
gcloud filestore instances describe nfs-server \
   --project=$(gcloud config get-value project) \
   --zone=$(gcloud config get-value compute/zone)
gcloud compute ssh worker-0
sudo apt-get -y update
sudo apt-get -y install nfs-common
```

### Test mounting the NFS filesystem on a worker
```bash
gcloud compute ssh worker-0
sudo mkdir /mnt/nfs
sudo mount 172.25.52.106:/vol1 /mnt/nfs
ls /mnt/nfs
sudo umount /mnt/nfs
```

### Claiming a persistent volume: database logs and shared filesystem
```bash
kubectl logs db-0
kubectl exec -it box-0 sh
ls /mnt/db-files/
```

### Cleanup: delete the NFS volume
```bash
gcloud filestore instances delete nfs-server \
   --project=$(gcloud config get-value project) \
   --zone=$(gcloud config get-value compute/zone)
```

### Auto-provisioned persistent volumes: create a GKE cluster and get credentials
```bash
gcloud beta container clusters create "kluster" \
   --project $(gcloud config get-value project) \
   --zone $(gcloud config get-value compute/zone) \
   --cluster-version "1.15.12-gke.2" \
   --machine-type "g1-small" \
   --image-type "COS" \
   --disk-type "pd-standard" \
   --disk-size "30" \
   --num-nodes "1"
gcloud container clusters get-credentials kluster \
   --zone $(gcloud config get-value compute/zone) \
   --project $(gcloud config get-value project)
```

### Auto-provisioned persistent volumes: create a PVC and check the PV
```bash
kubectl apply -f auto-pvc.yaml
kubectl get pvc
kubectl get pv
```

### Release the persistent volume and delete the cluster
```bash
kubectl delete pvc disk-rwo-10g
kubectl get pv
gcloud beta container clusters delete "kluster" \
   --project $(gcloud config get-value project) \
   --zone $(gcloud config get-value compute/zone)
```

---

## Chapter 13 — Multi-container Pod Design Patterns

This chapter has no executable shell commands. Its examples are YAML manifests only.

---

## Chapter 14 — Observability

### Debugging at the Kubernetes level: describe a Pod
```bash
kubectl describe pods nginx-d9bc977d8-h66wf
```

### Debugging at the Kubernetes level: cluster events
```bash
kubectl get events
kubectl get events -w
```

### Debugging inside containers
```bash
kubectl exec nginx-d9bc977d8-h66wf -- ls /usr/share/nginx/html
kubectl exec -it nginx-d9bc977d8-h66wf -- bash
ls /usr/share/nginx/html
exit
```

### Debugging Services: create and expose two replicas
```bash
kubectl create deployment nginx --image=nginx
kubectl scale deployment/nginx --replicas=2
kubectl expose deployment nginx --port=80
```

### Debugging Services: examine endpoints
```bash
kubectl get endpoints nginx
kubectl describe service nginx
```

### Debugging Services: match endpoints with Pod IPs
```bash
kubectl get pods -l app=nginx -o wide
```

### Logging
```bash
kubectl logs nginx
kubectl logs -l app=nginx --prefix
```

### Monitoring with kubectl top
```bash
kubectl top nodes
kubectl top pods
```

---

## Chapter 15 — Upgrading the Cluster

### Upgrade the controller: install the new kubeadm
```bash
gcloud compute ssh controller
sudo apt update && apt-cache policy kubeadm
sudo apt update && \
   sudo apt-get install \
   -y --allow-change-held-packages \
   kubeadm=1.19.0-00
```

### Upgrade the controller: hold kubeadm, drain, plan
```bash
sudo apt-mark hold kubeadm
kubeadm version -o short
kubectl drain controller --ignore-daemonsets \
   --delete-local-data
sudo kubeadm upgrade plan
```

### Upgrade the controller: apply, uncordon, upgrade kubelet and kubectl
```bash
sudo kubeadm upgrade apply v1.19.0
kubectl uncordon controller
sudo apt-get update && \
   sudo apt-get install \
   -y --allow-change-held-packages \
   kubelet=1.19.0-00 kubectl=1.19.0-00
sudo apt-mark hold kubelet kubectl
kubectl get nodes
```

### Upgrade the workers
```bash
kubectl drain worker-0 --ignore-daemonsets
gcloud compute ssh worker-0
sudo apt update && \
   sudo apt-get install \
   -y --allow-change-held-packages \
   kubeadm=1.19.0-00
sudo apt-mark hold kubeadm
kubeadm version -o short
sudo kubeadm upgrade node
sudo apt-get update && \
   sudo apt-get install \
   -y --allow-change-held-packages \
   kubelet=1.19.0-00 kubectl=1.19.0-00
sudo apt-mark hold kubelet kubectl
```

### Upgrade the workers: uncordon and verify
```bash
kubectl uncordon worker-0
kubectl get nodes
```

### Upgrading the operating system: drain and uncordon
```bash
kubectl drain $NODENAME --ignore-daemonsets
kubectl uncordon $NODENAME
```

### Back up a cluster: etcd snapshot
```bash
kubectl exec -it -n kube-system etcd-controller \
   sh -- -c "ETCDCTL_API=3 etcdctl snapshot save snapshot.db \
   --cacert /etc/kubernetes/pki/etcd/server.crt \
   --cert /etc/kubernetes/pki/etcd/ca.crt \
   --key /etc/kubernetes/pki/etcd/ca.key"
kubectl cp -n kube-system etcd-controller:snapshot.db snapshot.db
```

### Restore a cluster: check CA files and restore the etcd snapshot
```bash
ls -l /etc/kubernetes/pki/
docker run --rm \
   -v '/mnt:/backup' \
   -v '/var/lib/etcd:/var/lib/etcd' \
   --env ETCDCTL_API=3 \
   'k8s.gcr.io/etcd-amd64:3.1.12' \
   /bin/sh -c \
    "etcdctl snapshot restore /backup/snapshot.db ; mv /default.etcd/member/ /var/lib/etcd/"
```

### Restore a cluster: install the control plane again
```bash
gcloud config set compute/zone us-west1-c # or your selected zone
KUBERNETES_PUBLIC_ADDRESS=$(gcloud compute instances describe controller \
  --zone $(gcloud config get-value compute/zone) \
  --format='get(networkInterfaces[0].accessConfigs[0].natIP)')
sudo kubeadm init \
  --pod-network-cidr=10.244.0.0/16 \
  --ignore-preflight-errors=NumCPU \
  --apiserver-cert-extra-sans=$KUBERNETES_PUBLIC_ADDRESS \
  --ignore-preflight-errors=DirAvailable--var-lib-etcd
```

---

## Chapter 16 — Command-Line Tools

### kubectl completion
```bash
kubectl completion
source <(kubectl completion bash)
source <(kubectl completion zsh)
kubectl completion --help
```

### Managing the kubeconfig file
```bash
kubectl config
```

### Generic commands
```bash
kubectl apply
kubectl get
kubectl delete
```

### Generic commands, continued; creating and parameterizing workloads
```bash
kubectl edit
kubectl create namespace
kubectl run
kubectl run podname --image=imagename
kubectl create deployment
kubectl create deployment nginx --image=nginx
```

### kubectl create cronjob and create job
```bash
kubectl create cronjob
kubectl create cronjob pinghost --image=busybox \
--schedule="10 * * * *" \
-- sh -c 'ping -c 1 myhost'
man 5 crontab
kubectl create job
kubectl create job pinghost --image=busybox \
-- sh -c 'ping -c 1 myhost'
```

### Job from a cronjob; scale, autoscale, rollout; configuring workloads
```bash
kubectl create job pinghost --from=cronjob/pinghost
kubectl scale
kubectl autoscale
kubectl rollout
kubectl create configmap
```

### kubectl create secret
```bash
kubectl create secret
```

### Exposing Pods: kubectl create service
```bash
kubectl create service
kubectl create service clusterip my-svc \
--tcp=8084:80
kubectl create service nodeport my-svc \
--tcp=8084:80 --node-port=30080
kubectl create service loadbalancer my-svc \
--tcp=8084:80
```

### ExternalName Service, expose, authorization, annotate and label
```bash
kubectl create service externalname my-svc \
--external-name=an-svc.domain.com
kubectl expose
kubectl create role
kubectl create clusterrole
kubectl create rolebinding
kubectl create clusterrolebinding
kubectl create serviceaccount
kubectl auth
kubectl annotate
kubectl label
```

### Interacting with the application
```bash
kubectl attach
kubectl exec
kubectl cp
kubectl describe
kubectl logs
kubectl port-forward
kubectl port-forward type/name local-port:remote-port
```

### Interacting with the application, continued; managing clusters
```bash
kubectl proxy
kubectl top
kubectl taint
kubectl uncordon
kubectl cordon
kubectl drain
kubectl certificate
```

### Managing clusters, continued; getting documentation
```bash
kubectl cluster-info
kubectl version
kubectl api-versions
kubectl api-resources
kubectl explain
kubectl options
kubectl help
```

### Install Helm on Linux and macOS
Linux:
```bash
curl -LO https://get.helm.sh/helm-v3.3.0-linux-amd64.tar.gz
tar zxvf helm-v3.3.0-linux-amd64.tar.gz
sudo mv ./linux-amd64/helm /usr/local/bin/helm
# Test it is working correctly
helm version --short
```
macOS:
```bash
curl -LO https://get.helm.sh/helm-v3.3.0-darwin-amd64.tar.gz
tar zxvf helm-v3.3.0-linux-amd64.tar.gz
sudo mv ./linux-amd64/helm /usr/local/bin/helm
# Test it is working correctly
helm version --short
```

### Install Helm on Windows
```bash
url -LO https://get.helm.sh/helm-v3.3.0-windows-amd64.zip
# Unzip the downloaded file,
# Move the helm binary into your PATH,
helm version --short
```

### Install charts: repositories and install
```bash
helm repo list
helm repo add bitnami https://charts.bitnami.com/bitnami
helm repo list
helm install my-wp-install bitnami/wordpress
```

### Upgrade, history, and rollback
```bash
helm upgrade my-wp-install bitnami/wordpress
helm history my-wp-install
helm rollback my-wp-install 1
helm history my-wp-install
```

### Uninstall; create your own chart
```bash
helm uninstall my-wp-install
helm create my-nginx
tree my-nginx
```

### Package and install your chart
```bash
helm package my-nginx/
helm install test-my-nginx ./my-nginx-0.1.0.tgz
```

### Kustomize: example file structure
```bash
tree .
```

### Kustomize: apply and delete the base
```bash
cd base
kubectl apply -k .
# clean
kubectl delete -k .
```

### Rolling configuration update: apply, inspect, update
```bash
kubectl apply -k .
kubectl get deployments.apps nginx -o jsonpath='{.spec.template.spec.volumes[0].configMap.name}'
echo 'version 2' > index.html
kubectl apply -k .
```

### Rolling configuration update: verify the new ConfigMap and rollout
```bash
kubectl get deployments.apps nginx -o jsonpath='{.spec.template.spec.volumes[0].configMap.name}'
kubectl rollout history deployment nginx
```

