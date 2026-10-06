# ADR 033: OpenBao Integrated Raft Storage and Pre-Upgrade Lifecycle Gate Strategy

## Status
Accepted

## Context & Problem Statement
In the `athanor` cluster, OpenBao serves as the core secret management platform. OpenBao utilizes an internal state engine whose underlying schema updates dynamically during version upgrades. Because OpenBao storage migrations are strictly non-backward-compatible, simply rolling back a container image tag in FluxCD following a failed upgrade will leave the data store in an unreadable state.

Furthermore, traditional external storage backends add operational complexity. I need a native, highly available storage architecture for OpenBao that integrates cleanly with FluxCD GitOps workflows, automated S3 snapshot offloading (RustFS), and an unskippable deployment safety gate.

## Decision Drivers
* **Data Integrity:** Prevent data store corruption caused by irreversible database schema upgrades during automated FluxCD reconciliations.
* **GitOps Alignment:** Maintain zero-downtime rolling updates and automated lifecycle management without manual binary interventions.
* **Storage Independence:** Eliminate external database dependencies by leveraging native Raft storage backed by Longhorn CSI and S3 remote sync.

## Considered Options
1. **External Storage Engine (e.g., PostgreSQL / CloudNativePG):** Store OpenBao state in an external relational database. (Rejected: Introduces circular bootstrap dependencies; OpenBao must be healthy before external credentials can be fetched).
2. **Standard Helm Upgrades Without Gates:** Rely purely on FluxCD to rotate OpenBao container images without enforcing a prior data backup. (Rejected: Extremely unsafe; failure during schema migration permanently corrupts state).
3. **Integrated Raft Storage with Automated S3 Backups and Helm Pre-Upgrade Hooks:** Use OpenBao's native Raft consensus engine, schedule daily S3 backups via RustFS, and block version upgrades using an automated Helm `pre-upgrade` hook job.

## Decision Outcome
I will implement Option 3 as the cluster standard for OpenBao state management.

### Integrated Raft Architecture
- **State Mechanics:** OpenBao will run using native integrated Raft storage, maintaining internal consensus across replicas without external database dependencies.
- **Persistence:** Raft storage volumes will be provisioned using Longhorn CSI PVCs to provide resilient underlying block storage.

### Data Protection & Disaster Recovery Standard
- **Scheduled Backups:** A daily `CronJob` (`cronjob-scheduled-backup.yaml`) will execute a Raft snapshot at 3:00 AM via `bao operator raft snapshot save` and offload the snapshot artifact to S3 (RustFS).
- **Unskippable Pre-Upgrade Gate:** A dedicated Kubernetes `Job` (`job-pre-upgrade-hook.yaml`) with the `helm.sh/hook: pre-upgrade` annotation will trigger automatically prior to any HelmRelease image update.

- If the pre-upgrade snapshot fails or cannot be written to S3, Helm/Flux will abort the deployment immediately, leaving running OpenBao pods untouched.
[ FluxCD HelmRelease Bump ] ──► [ K8s Pre-Upgrade Hook Job ]
│
┌────────┴────────┐
SUCCESS            FAILURE
│                 │
▼                 ▼
[ Pod Rotation Begins ]  [ Upgrade Aborted ]

## Consequences
* **Positive:** Complete protection against non-downgradable schema changes during automated GitOps bumps.
* **Positive:** Zero circular dependencies during cluster bootstrap since Raft storage is self-contained.
* **Positive:** Daily disaster recovery snapshots offloaded out-of-band to RustFS S3.
* **Negative/Neutral:** Minor increase in deployment duration during OpenBao image updates due to snapshot generation execution time.

## Related ADRs

- **Related:** [ADR-039](039-openbao-raft-storage-architectural-change.md) (Accepted — owns the topology/storage axis: single replica, Longhorn volume snapshots), [ADR-059](059-openbao-dr-divergence-reconciliation.md) (Proposed — reconciles the 033↔039 DR divergence; no supersession)

## Schedule Amendment (2026-10-06)

The decision above specifies 3:00 AM. Amended to `0 10 * * *` (10:00 AM local): this single node is powered off overnight and guaranteed ON at 10:00, and Kubernetes CronJobs do not backfill missed schedules — 3:00 AM never fires here. Pre-upgrade hook coverage is unaffected (not schedule-bound). Original text above preserved for history.

## Last Reviewed

2026-10-06 — hour change only; storage approach, S3 destination, and pre-upgrade gate unchanged.


