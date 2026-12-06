# Chapter 13 — Multi-container Pod Design Patterns

A Pod can hold several containers that share network and storage resources. Use this only when the containers are tightly coupled: one main container, and helper containers that assist it.

> **No executable shell commands.** This chapter only presents YAML manifests. No commands were extracted, so there are no command blocks here. The patterns are summarized below for reference.

---

## Init container
Containers in `spec.initContainers` run one after another, in order, **before** the main containers. If an init container fails, the Pod fails immediately. The source gives two examples:
- **Initialize storage** (p. 170–171): a `gcr.io/cloud-builders/gcloud` init container copies files from a Cloud Storage bucket into an `emptyDir` volume, and the main `nginx` container serves them read-only.
- **Wait for another service** (p. 171–172): a `busybox` init container loops on `until wget http://backend/; do sleep 1; done`, so the main `api` container starts only once the backend is reachable.

## Sidecar container
An extra container in the same Pod that helps the main container while it runs. For example, it can adapt inbound or outbound traffic, or collect and expose its logs.

## Adapter container
A sidecar that intercepts **inbound** traffic and translates it to the protocol the main container expects. This lets you reuse the main container in different environments without changing its interface.

## Ambassador container
A sidecar that calls **external** services for the main container. The source's example: the main container asks its ambassador for data, and the ambassador queries SQLite in development or PostgreSQL in production.
