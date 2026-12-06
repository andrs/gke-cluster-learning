# Chapter 06 — Configuring Applications

An application can be configured in three ways:
- by passing arguments to the command;
- by defining environment variables;
- by using configuration files.

Command arguments can only be set declaratively, through the `command`/`args` fields of the container spec; `kubectl run` and `kubectl create` cannot set them. Most commands in this chapter are therefore the **imperative** equivalents of declarative manifests shown in the source.

**Placeholders in this chapter**
| Placeholder | Meaning |
|---|---|
| `nginx-xxxxxxxxxx-yyyyy` | Name of a Pod created by the `nginx` Deployment. Get the real name with `kubectl get pods`. |
| `nginx-85d7c97f64-9knh9`, `nginx-7d797b5788-xzw79` | Pod names from the source's example runs. Replace them with your own Pod name. |

---

## 1. Environment variables: declared directly (p. 50)
`kubectl run` accepts `--env` flags. `kubectl create deployment` does not, so for a Deployment, add the variables afterwards with `kubectl set env`.

```bash
kubectl run nginx --image=nginx \
  --env VAR1=value1 \
  --env VAR2=value2
kubectl create deployment nginx --image=nginx
kubectl set env deployment nginx \
  --env VAR1=value1 \
  --env VAR2=value2
```
**Expected result:** `pod/nginx created`, `deployment.apps/nginx created`, `deployment.apps/nginx env updated`.

---

## 2. Environment variables: specific keys from a ConfigMap or Secret (p. 53)
Creates a ConfigMap `vars` and a Secret `passwords` from literal values, then uses `--from` with `--keys` to inject **only some** of their keys (`var1`, `var2`, `pass1`) as environment variables. If a referenced key does not exist, the Deployment creation fails, unless the key is marked `optional` in the declarative form.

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

---

## 3. Environment variables: all keys from a ConfigMap or Secret (p. 55–56)
Without `--keys`, `kubectl set env --from` injects **every** entry of the ConfigMap or Secret.

```bash
kubectl create configmap vars \
  --from-literal=var1=value1 \
  --from-literal=var2=value2
kubectl create secret generic passwords \
  --from-literal=pass1=foo
kubectl create deployment nginx --image=nginx
kubectl set env deployment nginx \
  --from=configmap/vars
kubectl set env deployment nginx \
  --from=secret/passwords
```

---

## 4. Environment variables from Pod fields (p. 58)
**Prerequisite:** the source's Deployment that maps Pod fields (`metadata.name`, `metadata.namespace`, `metadata.uid`, `spec.nodeName`, `spec.serviceAccountName`, `status.hostIP`, `status.podIP`) to `POD_*` variables through `fieldRef`. This command prints those variables from inside the container.

```bash
kubectl exec -it nginx-xxxxxxxxxx-yyyyy bash -- -c "env | grep POD_"
```

Variables from container resource fields (`resourceFieldRef`, with an optional `divisor`) are set declaratively only. The source shows the results: `M_CPU_REQUEST=500`, `MEMORY_REQUEST=524288000`, `M_CPU_LIMIT=1000`, `MEMORY_LIMIT=1073741824`.

---

## 5. Configuration file from a ConfigMap (p. 61)
Creates an `nginx.conf` file, then a ConfigMap `config` from it. Each key of a mounted ConfigMap becomes a file in the mount directory. Mounted at `/etc/nginx/conf.d/` (declarative step in the source), the container gets `/etc/nginx/conf.d/nginx.conf`.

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
**Expected result:** `configmap/config created`.

> ⚠️ **Review:** the Deployment manifest the source uses to mount this ConfigMap (p. 61–62) has `template:` nested under `selector:` and `configMap: config` instead of `configMap: { name: config }`. Check it before applying.

---

## 6. Configuration file from a Secret (p. 62)
Creates a Secret `passwords` with the key `password`. Mounted at `/etc/passwords` (declarative step in the source), the container gets `/etc/passwords/password` containing `foobar`.

```bash
kubectl create secret generic passwords \
  --from-literal=password=foobar
```

> ⚠️ **Review:** in the source's mounting manifest (p. 63), `containers:` is indented under the `secret:` volume. Check it before applying.

---

## 7. Inspect files mounted from the downward API and projected volumes (p. 65–71)
Each command loops over the mounted files inside the container and prints each file name and its numbered contents.

### 7.1 Pod fields (`downwardAPI` volume at `/pod`)
**Prerequisite:** the source's Deployment mounting `metadata.name`, `namespace`, `uid`, `labels`, `annotations` under `/pod/metadata`.
```bash
kubectl exec nginx-xxxxxxxxxx-yyyyy bash -- -c \
  'for i in /pod/metadata/*; do echo $i; cat -n $i; echo ; done'
```

### 7.2 Container resource fields (`downwardAPI` volume at `/resources`)
**Prerequisite:** the source's Deployment with CPU/memory requests and limits mounted under `/resources`.
```bash
kubectl exec nginx-85d7c97f64-9knh9 bash -- -c \
  'for i in /resources/*/*; do echo $i; cat -n $i; echo ; done'
```
**Expected result:** `limits/cpu 1000`, `limits/memory 1073741824`, `requests/cpu 500`, `requests/memory 524288000`.

### 7.3 Mixed sources (`projected` volume at `/config`)
**Prerequisite:** the source's ConfigMap `values` and Deployment with a `projected` volume mixing ConfigMap keys and resource fields in the same directory.
```bash
kubectl exec nginx-7d797b5788-xzw79 bash -- -c \
  'for i in /config/*/*; do echo $i; cat -n $i; echo ; done'
```
**Expected result:** `cpu/limits`, `cpu/requests`, `cpu/value`, `memory/limits`, `memory/requests`, `memory/value`.
