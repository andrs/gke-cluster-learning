# Chapter 10 — Discovery and Load Balancing

Pods are short-lived: a Pod can be evicted at any time, and its replacement gets a different IP address. A **Service** makes Pods reachable over the network in a stable way, and an **Ingress** multiplexes several Services behind a single entry point.

**Placeholders and variables in this chapter**
| Name | Meaning |
|---|---|
| `HTTP_PORT`, `HTTPS_PORT` | NodePorts of the Ingress controller (example values `32351` and `31296`; read yours from `kubectl get services -n ingress-nginx`). |
| `WORKER_IP` | Public IP of `worker-0`, set by the command in 3.2. |

---

## 1. Services (p. 101–102)

### 1.1 Expose a Deployment
`kubectl expose` creates a Service in front of the Deployment's Pods. The declarative equivalent is a `Service` manifest with `ports` and a `selector`.

```bash
kubectl create deployment nginx --image=nginx
kubectl expose deployment nginx --port 80
kubectl get services
```

> ⚠️ **Review:** the command exposes the Deployment `nginx`, which creates a Service named `nginx`. The source's sample output and the test that follows (1.2) use a Service named **`webapp`**, as in its declarative manifest (`metadata.name: webapp`, selector `app: nginx`). Make sure the Service name you test matches the one you created.

### 1.2 Test the Service from another Pod
Starts a long-running `busybox` Pod named `box` and opens a shell in it:
```bash
kubectl run \
  --image=busybox box \
   sh -- -c 'sleep $((10**10))'
kubectl exec -it box sh
```
Inside the `box` container, call the Service by name, then leave:
```bash
wget http://webapp -q -O -
exit
```
**Expected result:** the nginx welcome page HTML.

---

## 2. Selectors, readiness, and endpoints (p. 103–105)
A Service sends traffic to the Pods whose labels match its `selector`, but only once a Pod is **Ready**: all its containers are ready, either because they have no `readinessProbe` or because the probe succeeds. The Endpoints controller keeps the list of effective backends in an **Endpoints** resource.

```bash
kubectl get endpoints nginx
kubectl get endpoints nginx -o yaml
```
**Expected result:** one `IP:80` entry per ready Pod; the YAML lists each backend Pod under `subsets.addresses[].targetRef`.

### 2.1 ClusterIP DNS
A ClusterIP Service (the default type) is reachable only from inside the cluster, at `<name>.<namespace>.svc.cluster.local`. Thanks to the `search` line in each container's `resolv.conf`, you can use the short name (`webapp`), `webapp.default`, `webapp.default.svc`, or the full name.

```bash
kubectl exec -it box cat /etc/resolv.conf
```
**Expected result:** `search default.svc.cluster.local svc.cluster.local cluster.local`.

Other Service types (this section has no commands): **NodePort** opens a port (30000–32767 by default) on every node; **LoadBalancer** also creates an external load balancer on managed clusters (GKE, AKS, EKS); **ExternalName** redirects to an external DNS name with a CNAME record.

---

## 3. Ingress (p. 106–114)
An Ingress works like an Apache or nginx virtual host: it routes requests by hostname and path, so several applications can share one load balancer. Ingress resources need an **Ingress controller** installed in the cluster.

### 3.1 Install the nginx Ingress controller
Installs ingress-nginx v0.34.1 (bare-metal provider), then reads the NodePorts it listens on and stores them in variables.

```bash
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v0.34.1/deploy/static/provider/baremetal/deploy.yaml
kubectl get services -n ingress-nginx
HTTP_PORT=32351
HTTPS_PORT=31296
```
The values `32351` and `31296` are from the source's example run. Use the ports shown by `kubectl get services -n ingress-nginx` (mapped to 80 and 443).

### 3.2 Open the firewall and test the controller
The `ingress-nginx` Service is of type NodePort, so it is reachable on each worker. This adds a firewall rule for both ports, stores `worker-0`'s public IP, and tests HTTP and HTTPS.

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
**Expected result:** `404 Not Found` from nginx for both. The controller is running and sends unmatched requests to its default backend.

### 3.3 Route all traffic to one application
Deploys an Apache server (`httpd`), exposes it, and creates an Ingress whose default backend is that Service.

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
**Expected result:** `<html><body><h1>It works!</h1></body></html>`.

### 3.4 Route by hostname to several applications
Deploys a second app (`kennship/http-echo` on port 3000), replaces the first Ingress with one that routes `webapp.com` to `webapp` and `echo.com` to `echo`, and tests each host with a `Host` header. The last command connects over HTTPS.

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
curl -H 'Host: echo.com' http://$WORKER_IP:$HTTP_PORT/
curl -H 'Host: webapp.com' http://$WORKER_IP:$HTTP_PORT/
curl -k -v -H 'Host: webapp.com' https://$WORKER_IP:$HTTPS_PORT/
```
**Expected result:** a JSON echo of the request for `echo.com`; `It works!` for `webapp.com`. Over HTTPS, the controller presents its default `Kubernetes Ingress Controller Fake Certificate`.

### 3.5 HTTPS with your own certificate
Generates a self-signed certificate for `echo.com` (the steps are the same with a signed one) and stores it in a TLS Secret.

```bash
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -out echo-ingress-tls.crt \
    -keyout echo-ingress-tls.key \
    -subj "/CN=echo.com/O=echo-ingress-tls"
kubectl create secret tls echo-ingress-tls \
    --key echo-ingress-tls.key \
    --cert echo-ingress-tls.crt
```
Then add a `tls` section to `plex-ingress`, with `hosts: [echo.com]` and `secretName: echo-ingress-tls`. The source shows the full manifest; it has no apply command for it.

Check which certificate each host gets (`--resolve` maps the hostname to the worker IP):
```bash
curl -k -v --resolve echo.com:$HTTPS_PORT:$WORKER_IP https://echo.com:$HTTPS_PORT/
curl -k -v --resolve webapp.com:$HTTPS_PORT:$WORKER_IP https://webapp.com:$HTTPS_PORT
```
**Expected result:** `echo.com` gets the new `CN=echo.com; O=echo-ingress-tls` certificate; `webapp.com` still gets the fake default certificate.

> ⚠️ **Review:** the source gives no command to apply the updated `plex-ingress` manifest with the `tls` section. You need to apply it before running these checks.
