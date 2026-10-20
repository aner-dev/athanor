# ADR-035: Standardization of S3 Secret Paths in OpenBao and ExternalSecret Scoping

- **Status:** Accepted
- **Date:** 2026-08-03
- **Deciders:** DevOps / Platform Engineering
- **Technical Domain:** Security, Secrets Management, Object Storage (RustFS), GitOps

## Context and Problem Statement
Previously, credentials for application backups and storage services (such as RustFS S3 buckets) were duplicated across multiple OpenBao paths (e.g., `observability/rustfs` vs. `storage/rustfs`) or bundled into monolithic Kubernetes Secrets (`vm-auth-credentials`). 

This pattern introduced two main issues:
1. **Secret Drift & Maintenance Overhead:** Rotating a secret in one OpenBao path broke dependent services that pointed to un-updated duplicate paths.
2. **Violation of Least Privilege:** Bundling API tokens (e.g., reload keys) with S3 storage credentials inside a single Kubernetes Secret granted unnecessary access to consuming workloads.

## Decision Drivers
* Enforce **Single Source of Truth (SSoT)** for all secrets stored in OpenBao.
* Adhere to the **Principle of Least Privilege** across Kubernetes workloads.
* Minimize the **blast radius** of credential leaks.
* Maintain a clean, self-documenting OpenBao path hierarchy.

## Considered Options
1. **Option 1 (Status Quo):** Duplicate S3 keys under consumer paths (e.g., `observability/victoriametrics`, `storage/longhorn`).
2. **Option 2 (Single Shared Key):** Use a single global master key stored at `storage/rustfs` for all applications.
3. **Option 3 (Hierarchical Consumer-Scoped Path Scheme - Chosen):** Standardize all RustFS S3 credentials under `rustfs/credentials/<app-name>-backup/` in OpenBao, while decoupling Kubernetes `ExternalSecret` manifests by target consumer.

## Decision Outcome
Chosen Option: **Option 3**.

We will structure OpenBao KVV2 paths for S3 storage as follows:
* `secret/data/rustfs/admin`: Master/Admin credentials for the RustFS cluster itself.
* `secret/data/rustfs/credentials/<app-name>-backup`: Application-specific S3 access keys and bucket credentials.

On the Kubernetes side, `ExternalSecret` resources must be split 1:1 by workload responsibility (e.g., separating application HTTP auth keys from backup storage keys).

### Positive Consequences
* **Reduced Blast Radius:** If `victoriametrics-backup` credentials leak, only the metrics bucket is exposed.
* **No Secret Drift:** Every application key has one—and only one—canonical location in OpenBao.
* **Granular ACL Policies:** OpenBao policies can restrict Kubernetes namespaces to read only their designated sub-path under `rustfs/credentials/`.

### Negative Consequences
* Requires initial migration and refactoring of existing `ExternalSecret` manifests across the repository.

## Pros and Cons of the Options

### Option 1: Duplicate S3 keys
* **Good:** Simple for teams to create self-contained app secrets without coordination.
* **Bad:** Severe risk of secret drift upon key rotation; violates SSoT.

### Option 2: Single Global Key
* **Good:** Minimal configuration overhead in OpenBao.
* **Bad:** Massive blast radius; any compromised app can read/wipe all cluster buckets.

## Related ADRs

- **Partially superseded by:** [ADR-088](088-secret-payload-contract.md)
  (Secret payload contract).
- **Surviving rule:** split credentials 1:1 by workload responsibility.
- **Superseded family:** `rustfs/credentials/<app-name>-backup` is replaced by
  the mount-relative `k8s/<namespace>/<component>` path family.
