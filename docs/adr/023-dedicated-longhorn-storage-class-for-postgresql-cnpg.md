# ADR-023: Dedicated Longhorn Storage Class for PostgreSQL (CNPG)

## Status
Superseded by ADR-104 (partial — class governance half only; performance rationale survives)

## Context
By default, the `athanor` homelab cluster shares a global `longhorn` storage class. While a multi-replica, distributed storage profile works well for generic, stateless, or simple stateful workloads, it introduces significant technical issues when paired with an advanced database engine like CloudNativePG (CNPG). 

Running PostgreSQL on standard distributed storage parameters on a single-node bare-metal system yields two critical structural failures:
1. **Network I/O Overhead & Latency:** Standard block storage engines talk over local virtual network interfaces to write data blocks across nodes. Without explicitly matching volume location to execution context, database engines experience high disk latency.
2. **Write Amplification (SSD Wear):** CloudNativePG manages high availability at the application layer through native streaming replication protocols (Primary-Standby instances). Layering a multi-replica storage architecture underneath an already-replicated database layer multiplies the underlying disk operations, drastically reducing physical NVMe drive endurance.

## Decision
Create and enforce a isolated, tailored StorageClass called `longhorn-postgres` exclusively for database workloads managed by the CloudNativePG operator. This profile intentionally deviates from cluster defaults by modifying two core configuration keys:
* `data-locality: strict-local` (Forces the storage engine to keep the active data volume pinned directly to the exact physical node running the active PostgreSQL Pod).
* `numberOfReplicas: 1` (Disables underlying storage-layer replication, passing high-availability responsibilities completely up to the CNPG application layer).

## Rationale

| Target Metric | Default Cluster Storage Profile | Dedicated Database Storage Profile (`longhorn-postgres`) |
| :--- | :--- | :--- |
| **Data Proximity** | Distributed over cluster virtual networks dynamically. | **Strictly Localized:** Volume blocks are kept strictly on the host execution node. |
| **Replication Layer** | Storage-layer replication loops active by default. | **Delegated to Application:** Handled strictly by CNPG streaming binaries. |
| **Hardware Health** | High write amplification risks premature NVMe endurance exhaustion. | **Minimized Wear:** Native write speeds preserve single-node NVMe sectors. |
