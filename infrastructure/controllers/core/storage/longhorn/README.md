
# networking 
## host communication 
- decision: I've allowed non-port restrincted host ingress traffic for longhorn

For `host` entities in storage drivers like Longhorn, you have two safe patterns:

1. **Unrestricted Host Egress (Recommended for Storage Operators):** Allow open egress to `- toEntities: [host]` without `toPorts`. Because storage engines dynamically allocate ports for volume block devices on the node, restricting host egress by static port ranges causes silent failures when scaling volumes.
    
2. **Explicit Port Range Rule (If Hardening is Mandatory):** Scope host egress to include the full dynamic Longhorn range (`3260` plus `9500-9600`).
## `iscsid` host daemon
Since `iscsid` runs as a daemon on the host node (the iSCSI initiator), it initiates TCP connections into Longhorn’s Instance Manager / Engine Pods (acting as the iSCSI target).

Because your `ccnp-infra-controllers` manifest specifies:

YAML

```
ingress:
  - fromEntities:
      - host
      - health
```

This permits **any incoming TCP connection originated from the host entity on any destination port** into the pods governed by that selector. The incoming connection from `iscsid` to port `3260` is completely covered by this rule.

### Connection Initiation & Egress Requirements

**No, Longhorn does not initiate TCP connections to `iscsid` over the network.** You do **not** need to enable an egress rule for `iscsid <-> longhorn` network traffic.

#### Why Network Egress Is Not Needed for `iscsid`:

1. **IPC/Container Escape Strategy:** Longhorn manages host daemons like `iscsiadm` and `iscsid` locally by mounting the host’s `/proc`, `/sys`, and control sockets into the `longhorn-manager` pod. It uses Linux namespace switching (`nsenter`) to invoke host binaries directly on the host stack.
    
2. **Data Path Direction:** In the network layer, the data path strictly flows **Host (`iscsid` / block kernel layer) $\rightarrow$ Longhorn Pod (Target)**. Longhorn acts strictly as a server listening on port `3260`.
    

#### The Only Longhorn Egress Traffic to Keep in Mind:

- **Storage Replica Traffic:** Engine pods talking to Instance Manager replicas on other nodes (Pod IP to Pod IP within `longhorn-system`).
    
- **Backup Targets:** Egress to S3 or NFS (outside the cluster or on external subnets) if you configure backups.
    
- **Kubernetes API Server:** Egress to `kube-apiserver` on `6443` (already allowed in your baseline).


# backups
## `VolumeSnapshot` over `Backup`
### Why Use `VolumeSnapshot` (`type: bak`) Over Raw Longhorn CRDs?

1. **GitOps & Tooling Standardization (Velero / FluxCD):** Ecosystem tools like **Velero** do not know what a Longhorn `Backup` CRD is, but they **do** know standard Kubernetes `VolumeSnapshot` CRDs. Using standard CSI snapshots allows Velero to orchestrate your application backups natively.
    
2. **Portability:** If you ever migrate from Longhorn to another CSI driver (like Rook-Ceph or TopoLVM), your application manifests (`VolumeSnapshot`) stay identical—only the underlying `VolumeSnapshotClass` changes.
    
3. **Automated Cleanup:** Deleting the `VolumeSnapshot` in Kubernetes automatically instructs Longhorn to prune and clean up the incremental blocks stored in your S3 bucket (if `deletionPolicy: Delete`).
    

### The Recommended Model for Your `athanor` Cluster

- **For On-Demand / Pre-Upgrade Snapshots:** Use standard `VolumeSnapshot` with `type: snap` (fast local NVMe snapshot).
    
- **For On-Demand Manual Offsite Backups:** Use standard `VolumeSnapshot` with `type: bak` (sends incremental blocks to S3).
    
- **For Automated Daily Offsite Backups:** Use Longhorn `RecurringJob` (`longhorn.io/v1beta2`) attached via PVC annotations. This gives you cron schedules and retention rules without creating hundreds of manual `VolumeSnapshot` manifests in Git.


# preupgradeJob
**I do not need to create a `Job` resource yourself.**

When you set `preUpgradeChecker.jobEnabled: false`, you are simply telling the Helm engine: _"Skip spawning the temporary pre-upgrade check Job during rendering."_

### What Happens Behind the Scenes

1. **When `true` (Default):** Helm renders a temporary Kubernetes `Job` resource (`longhorn-pre-upgrade-...`). This job runs short verification scripts before the rest of Longhorn applies.
    
2. **When `false`:** Helm skips rendering that `Job` manifest entirely. The release applies Longhorn Manager, CSI drivers, and UI directly.
    

Because this pre-check is completely optional, **disabling it does not require you to supply a replacement manifest.**

### Why Disabling It is Good for GitOps (FluxCD)

In a GitOps engine like FluxCD or ArgoCD, Helm hooks and pre-installation jobs create two distinct operational headaches:

- **ServiceAccount Deadlocks:** On a fresh install, the pre-upgrade job often attempts to run before the `ServiceAccount` and `RBAC` roles in the same chart have been reconciled, causing the job to fail with a `forbidden` error.
    
- **Reconciliation Stalls:** GitOps controllers expect declarative states. If a Helm hook `Job` hangs or takes too long to pull its image, Flux will mark the entire `HelmRelease` as failed/stalled.
- 
