# ADR-034: S3 Storage Taxonomy & Path Standardization

## Status
**Superseded by:** [ADR-047](047-rustfs-s3-buckets-naming-convention.md)

## Context
Multiple cluster workloads (CloudNative-PG, VictoriaMetrics, Linkding, Forgejo) perform automated state backups to self-hosted S3 storage (RustFS). Previously, bucket names were declared arbitrarily (`s3://backups/`, `s3://victoriametrics-backups/`), leading to fragmented IAM policies, inconsistent cleanup retention, and policy drift across namespaces.

## Decision
I establish a strict, two-bucket taxonomy for all S3 storage across the `athanor` cluster:

1. **`athanor-backups` (System State)**
   - **URI Schema:** `s3://athanor-backups/<service-name>/`
   - **Target Data:** Database WAL archives, TSDB snapshots, application dumps.
   - **Lifecycle Rule:** Automated deletion/rotation allowed.
2. **`athanor-media` (Immutable User Assets)**
   - **URI Schema:** `s3://athanor-media/<category>/`
   - **Target Data:** User photos, personal documents, persistent blob assets.
   - **Lifecycle Rule:** WORM/Immutable or strict non-expiring lifecycle.

## Consequences
- All manifest definitions (`destinationPath`, `destination`) must strictly use `s3://athanor-backups/<service-name>/`.
- IAM access keys and Cilium storage contracts align with `athanor-backups` bucket boundaries.
