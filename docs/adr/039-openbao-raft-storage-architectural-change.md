# ADR-039: Single-Replica Integrated Raft Storage for Secrets Management

## Status

Accepted

## Context

Initial platform design evaluations considered deploying a multi-replica OpenBao cluster utilizing Raft consensus across three pods, or alternatively offloading storage to an external PostgreSQL instance via CloudNative-PG (CNPG).

Upon architectural audit of a single-node Kubernetes cluster (where all workloads, control planes, and persistent volumes execute on a single physical host and single NVMe storage unit), multi-replica Raft consensus fails to deliver high availability or physical fault tolerance. Node reboots or drive failures compromise all replicas simultaneously. Conversely, maintaining a multi-node Raft peer set introduces severe storage I/O amplification from continuous write-ahead log (WAL) synchronization, inter-pod heartbeat discovery overhead, and increased operational unseal complexity.

Furthermore, integrating an external database backend such as CloudNative-PG introduces a severe bootstrapping circular dependency. OpenBao requires database availability to initialize, while infrastructure operators and database components rely on OpenBao for credential resolution during platform cold boots.

## Decision

OpenBao utilizes native Integrated Storage (`storage "raft"`) constrained to a single replica (`replicas: 1`). Quorum consensus mechanisms are intentionally bypassed, leveraging Raft strictly as a zero-dependency, high-performance embedded storage engine (BoltDB) writing directly to local persistent storage.

Data persistence and disaster recovery are decoupled from application-level consensus and assigned entirely to the storage layer via Longhorn persistent volume snapshots and backup workflows.

|**Architectural Component**|**Target Implementation Layer**|**Senior Audit Question**|
|---|---|---|
|**Storage Engine**|Integrated Storage (`storage "raft"`)|Does the storage backend operate without external network dependencies during platform boot?|
|**Workload Topology**|`StatefulSet` (`replicas: 1`)|Are unnecessary cross-pod Raft peer heartbeats and duplicate NVMe volume writes eliminated?|
|**Disaster Recovery**|Longhorn CSI Volume Snapshots|Is state recoverable independently of multi-node application-level quorum?|

## Consequences

- **Bootstrapping Isolation:** OpenBao boots independently without waiting for external database operators or cluster networking meshes to stabilize.
    
- **Storage I/O Minimization:** Disk write operations are restricted to direct local commits, eliminating cross-replica WAL replication noise on the underlying storage drive.
    
- **Operational Simplicity:** Cluster state maintenance, auto-unseal pipelines, and backup execution are consolidated into a single predictable control path.
    
- **Absence of Hardware HA:** Physical hardware redundancy is not present at the application layer; system availability remains bound to the health of the single host node.
    


```markdown
# OpenBao Architecture Summary (Single-Node Homelab)

1. Hardware Limitation: Running 3 replicas on a single physical host yields NO hardware HA or physical fault tolerance.
2. Waste Analysis: Multi-replica Raft creates unnecessary Longhorn storage I/O and networking heartbeats.
3. Optimal Design: 1 Replica using Raft storage provides clean persistence without distributed consensus overhead.
```

## Related ADRs

- **Related:** [ADR-033](033-openbao-raft-storage-and-pre-upgrade-hook-strategy.md) (Accepted — owns the lifecycle/backup axis: snapshot cadence, S3 offload, pre-upgrade gate), [ADR-059](059-openbao-dr-divergence-reconciliation.md) (Proposed — reconciles the 033↔039 DR divergence; no supersession)

