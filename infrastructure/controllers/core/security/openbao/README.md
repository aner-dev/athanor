# `transit-deployment.yaml`
## `Service.spec.selector`
### Why standardizing on `app.kubernetes.io/component` is better

- **Deployment `spec.selector.matchLabels` Rule:** Kubernetes forbids changing `spec.selector` on an existing `apps/v1` Deployment without recreating it. Changing the selector on the Service side avoids modifying or re-creating the Deployment.
    
- **K8s Recommended Labels:** Standard `app.kubernetes.io/*` keys are better practice than non-standard `app: openbao-transit` labels.
-
# PriorityClass Placement Rationale

1. Platform Infrastructure Tiering: OpenBao acts as a core operational dependency alongside ESO and FluxCD, making infra-operations (750M) the natural architectural tier.
2. Foundation Isolation: Reserving infra-foundation (1B) exclusively for Cilium and CoreDNS prevents non-critical operator churn from interfering with essential CNI/DNS scheduling.
3. Node Eviction Safeguard: Standardizes preemption hierarchy so tenant workloads are evicted prior to essential security management components.

# OpenBao Service Architecture Summary

1. openbao-internal (Headless): Mandatory for local Raft storage engine initialization and CoreDNS hostname lookup.
2. openbao-active (ClusterIP): Recommended routing endpoint for Gateway API / HTTPRoute resources.
3. openbao-standby (Disabled): Decommissioned as standby states are impossible with a single replica.
4. Observability Target: Scraped at the Pod level (openbao-0:8200), never through load-balanced Service IPs.

# OpenBao UI Architecture

1. Embedded Execution: The UI is built directly into the core OpenBao binary and served from port 8200 alongside the API.
2. Pod Footprint: No sidecar containers or extra UI deployments are required in your StatefulSet pod.
3. Ingress Routing: HTTPRoute resources route directly to `openbao-active:8200` to serve both API clients and browser UI traffic.

# storage 
## backup strategy

**The strategy is documented in full at
[`docs/guides/openbao-backup-strategy.md`](../../../../../docs/guides/openbao-backup-strategy.md)** —
the three pieces (Raft export, transit seal, out-of-band material), why Velero must
not adopt the Raft volume, and the restore order. Deciding ADR:
[ADR-150](../../../../../docs/adr/150-openbao-backup-lane.md).

Why a custom two-container Job instead of the chart's `snapshotAgent`:

|**Feature**|**This setup**|**Helm snapshotAgent**|
|---|---|---|
|**Pre-Upgrade Helm Hooks**|Planned, **not implemented** (see the gate row below)|**Not Supported** (CronJob schedule only)|
|**S3 Endpoint Customization**|**Fully Configurable** (`--endpoint-url http://rustfs...`)|**Restricted** (Tightly coupled to AWS S3 endpoints; hard to map custom S3 protocols like RustFS)|
|**Container Footprint**|Official `openbao` CLI + Official `aws-cli`|Unofficial/Third-party helper image (`openbao-snapshot-agent`)|

## rustfs setup: create the bucket
```bash
aws --endpoint-url http://rustfs.rustfs.svc.cluster.local:9000 s3 mb s3://my-openbao-backups
```
## create the k8s secret
```bash
kubectl create serviceaccount openbao-backup-sa -n openbao
```

The `rustfs-secrets` Secret is projected by the ExternalSecret in this directory
from the payload contract (`contracts/contract.yaml`). Do not create it by hand.

# OpenBao Security Architecture (`athanor` cluster)

## Overview & Storage Architecture
OpenBao is deployed using **Integrated Raft Storage** backed by Longhorn CSI PVCs. This eliminates external database bootstrap circularities while ensuring state consensus across cluster replicas.

> 💡 **Architectural Decision Record:** For detailed rationale on integrated Raft consensus, non-downgradable schema protection, and disaster recovery topology, see [ADR 033: OpenBao Integrated Raft Storage and Pre-Upgrade Lifecycle Gate Strategy](../../../docs/adr/033-openbao-raft-storage-and-pre-upgrade-hook-strategy.md).

## Backup & Upgrade Protection Matrix

| Manifest Path | Purpose | Execution Trigger | Action |
| :--- | :--- | :--- | :--- |
| `base/storage/openbao-cronjob-scheduled-backup.yaml` | Routine Disaster Recovery | Daily at 10:00 UTC (`0 10 * * *`) — staggered ahead of the Velero 14:30 lane | Saves a Raft snapshot and uploads it to the RustFS bucket. Measured 2026-11-25: 3 most recent Jobs `Complete`; 2 `Failed` at 16d, with **no alert** on staleness |
| `base/storage/job-pre-upgrade-hook.yaml` | Unskippable Deployment Gate | Helm `pre-upgrade` lifecycle hook | **NOT IMPLEMENTED — this file does not exist.** ADR-033 decided it; the absence is recorded as implementation debt in ADR-150 decision 6, and this row stays until the file lands or the decision is formally dropped |

## Operational Commands

### Manual Snapshot Verification
To trigger a manual snapshot outside of automated schedules:
```bash
kubectl exec -n openbao openbao-0 -- bao operator raft snapshot save /tmp/manual-backup.snap
```

# Architectural Rule of Thumb for Openbao Athanor setup

> **Platform Infrastructure (Engine, Storage, Listener, Audit Stdout)** $\longrightarrow$ **HelmRelease HCL**
> 
> **Identity & Secrets (KV paths, Roles, OIDC Policies, AppRoles)** $\longrightarrow$ **OpenTofu (`.tf`)**

# HCL config block rationale 
- why not put it in `tofu/openbao-iac`? 
## why keeping it in the `HelmRelease` is superior?

| Metric | Server HCL (HelmRelease) | OpenTofu Provider (`vault_audit`) |
| :--- | :--- | :--- |
| **Lifecycle Readiness** | **Instant (t=0):** Active the exact second OpenBao boots. | **Delayed:** Requires pod boot $\rightarrow$ unseal $\rightarrow$ OpenTofu run. |
| **Bootstrap Audit Gap** | **Zero:** Audits unseal attempts, root token usage, and setup. | **Un-audited window:** Initial setup actions go un-logged until Tofu runs. |
| **Resilience & Coupling** | **Self-contained:** Works even if OpenTofu or API crashes. | **Coupled:** Dependent on OpenTofu provider API authentication. |
| **Storage Failure Risk** | **Zero:** `/dev/stdout` never fills up or locks the API. | Same (if set to stdout), but harder to configure via API. |


### 1. Zero Audit Gaps During Cluster Bootstrapping

If you manage the audit device via OpenTofu, OpenBao must first boot, be unsealed, and accept API connections before OpenTofu can execute `vault_audit`.

This creates a **security blind spot**: any API calls made _during_ cluster initialization or emergency unsealing happen before OpenTofu applies the audit resource, leaving those early operations un-audited.

Declaring `audit "file" "file_stdout"` inside the `config:` block of the HelmRelease guarantees that auditing is enabled at the engine kernel level **the exact millisecond OpenBao starts**.

### 2. Eliminates the "Fail-Closed" Storage Lockout

OpenBao enforces a strict security invariant: **If an audit device fails to write a record, OpenBao halts all API operations.**

When configured to write to `/dev/stdout` in the HelmRelease, logs flow directly into the container engine's pipe (`containerd`). It cannot run out of disk space, corrupt a volume, or cause OpenBao to enter a fail-closed lock state.




# TO-DO list 
## observability
- [ ] all the `vm` stack is pending 
## networking 
- [ ] all the `cilium` stack is pending (`cnp.yaml`)
  - maybe more than 1 `cnp` due to the 3 openbao's services (adding the `LoadBalancer` as the 4th)

# deployment documentation
## label strategy & standard


