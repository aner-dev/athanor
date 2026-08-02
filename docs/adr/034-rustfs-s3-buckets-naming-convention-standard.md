# ADR 34: Standardized RustFS S3 Bucket Naming Conventions

* **Status:** Accepted
* **Date:** 2026-08-02
* **Deciders:** Infrastructure Platform / Homelab Operator
* **Technical Domain:** Storage, Backup Strategy, OpenBao, GitOps (`athanor` Cluster)

---

## Context and Problem Statement

As stateful services (OpenBao, Longhorn, Forgejo) in the `athanor` cluster implement automated snapshotting and object storage capabilities, a clear naming standard is required for RustFS S3 buckets. 

Without an explicit convention:
1. Bucket names risk becoming arbitrary (e.g., `my-openbao-backups`, `test-data`), causing confusion during audit and teardown phases.
2. Cross-cluster data replication or multi-environment deployments (e.g., adding `athanor-dr` or off-site S3 sync to Cloudflare R2/AWS) lead to bucket name collisions.
3. Writing IAM policies or automated backup cleanup scripts becomes brittle due to lack of standard prefixes.

---

## Decision Drivers

* **Global Uniqueness Compliance:** S3 bucket names must follow RFC 1123 / AWS S3 DNS compliance standards.
* **Deterministic Layout:** Engineers/operators must be able to infer a bucket name without checking documentation or running discovery commands.
* **Multi-Cluster Readiness:** Names must allow future off-site replication without namespace conflicts.
* **IAM & Automation Simplicity:** Prefix-based patterns (`backup-*`) enable granular scoping in access policies and object lifecycle rules.

---

## Considered Options

* **Option 1:** Generic / Application-Only Names (`openbao-backups`, `my-openbao-backups`).
* **Option 2:** Application-First with Cluster Suffix (`openbao-backups-athanor`).
* **Option 3:** Purpose-First with Cluster Suffix (`backup-<app>-<cluster>`) — **ACCEPTED**.

---

## Decision Outcome

**Chosen Option:** **Option 3 (`backup-<app>-<cluster>`)**.

All S3 buckets provisioned on RustFS or external S3 providers MUST follow a strict three-part layout:

$$\text{Format:} \quad \texttt{<purpose>-<app-name>-<cluster-name>}$$

### Naming Schema Rules

1. **`purpose` (Prefix):** Functional bucket category (`backup`, `artifacts`, `media`, `logs`).
2. **`app-name`:** Target service name matching its Kubernetes workload or Helm release (`openbao`, `forgejo`, `longhorn`).
3. **`cluster-name` (Suffix):** Target Kubernetes cluster context (`athanor`).

### Standardized Bucket Reference Table

| Target Workload | Purpose | Bucket Name (`RustFS`) | S3 Object Key Pattern |
| :--- | :--- | :--- | :--- |
| **OpenBao** | Snapshot Backups | `backup-openbao-athanor` | `snapshots/openbao-YYYY-MM-DD.snap` |
| **Forgejo** | Repository Dumps | `backup-forgejo-athanor` | `dumps/forgejo-YYYY-MM-DD.tar.gz` |
| **Longhorn** | Volume Snapshots | `backup-longhorn-athanor` | `v2/volumes/...` |

---

## Consequences

### Positive
* **Zero Collision Risk:** Multi-cluster replication to real S3 or off-site endpoints will not cause namespace conflicts.
* **Script & CI Uniformity:** Automation scripts can programmatically construct bucket URLs using environment variables (`s3://backup-${APP_NAME}-${CLUSTER_NAME}`).
* **Scannability:** `aws s3 ls` output displays neatly grouped buckets sorted by function (`backup-*`).

### Negative / Trade-offs
* Slightly longer string lengths in CronJob manifests and environment variables.

---

## Verification Commands

To enforce this decision during infrastructure provisioning, run:

```bash
# Create bucket following ADR 0004
aws --endpoint-url [http://rustfs.storage.svc.cluster.local:9000](http://rustfs.storage.svc.cluster.local:9000) s3 mb s3://backup-openbao-athanor

# Verify bucket list
aws --endpoint-url [http://rustfs.storage.svc.cluster.local:9000](http://rustfs.storage.svc.cluster.local:9000) s3 ls
``` 

