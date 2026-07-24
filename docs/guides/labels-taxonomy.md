# Athanor Cluster: Label & Metadata Taxonomy (v3.1)

This document establishes the Standard Operating Procedure (SOP) for metadata propagation across the `athanor` GitOps cluster.

---

## 1. Identity Layer (Native Kustomize Engine)

* **Defined in:** `apps/<APP>/base/kustomization.yaml` (using `commonLabels` or `labels`)
* **Purpose:** Persistent "Who am I?" labels used for core service discovery, inventory tracking, and local workload selection.
* **Pod Propagation:** 
  * **Native Workloads:** Automatically injected into Pod templates by Kustomize.
  * **CRDs / Operators:** **Manually declared** inside the CRD's pod template/metadata inheritance specs (e.g., CNPG's `inheritedMetadata`).

| Key | Example | Logic / Rules |
| :--- | :--- | :--- |
| `app.kubernetes.io/name` | `forgejo` | The primary identifier for the application stack. |
| `app.kubernetes.io/component` | `database` | Distinguishes architectural tiers (`web`, `db`, `cache`, `worker`). |
| `app.kubernetes.io/part-of` | `platform-foundation` | Groups individual applications into larger logical suites. |
| `athanor.io/role` | `app` | Functional system categorization (`gateway`, `app`, `operator`, `exporter`). |

---

## 2. Governance Layer (Flux Orchestrator)

* **Defined in:** `clusters/athanor/04-applications.yaml` or `02-controllers.yaml` (using `commonMetadata`)
* **Purpose:** Dynamic "Where am I?" parameters applied at the cluster root level for policy enforcement, ownership, and GitOps tracking.
* **Boundary Warning:** This metadata **only** stamps the outer resource JSON envelope in etcd. It **never** propagates down to running pods.

| Key | Example | Logic / Rules |
| :--- | :--- | :--- |
| `athanor.io/environment` | `production` | Isolates environments (`production`, `staging`, `lab`). |
| `athanor.io/owner` | `aner` | Engineering accountability attribute. |
| `athanor.io/criticality` | `tier-1` | Controls alert severity escalation pathways and priority routing. |
| `app.kubernetes.io/managed-by` | `flux` | Automatically applied to track resources managed by the GitOps delivery engine. |

---

## 3. Functional & Capability Layer (Target Manifests)

* **Defined in:** Individual resource manifests (e.g., `service.yaml`, `gateway.yaml`, `cnpg-cluster.yaml`).
* **Rule:** **NEVER** place these in a base `kustomization.yaml`. They must be applied directly to the specific resources they configure to avoid mutating selectors globally.

### A. Networking & Security (Cilium, Gateway API & PKI)
| Key | Example | Strategic Purpose |
| :--- | :--- | :--- |
| `athanor.io/network-zone` | `secure` | Enforces zero-trust eBPF firewalls via CiliumNetworkPolicies. |
| `athanor.io/gateway-scope` | `internal` | Limits Gateway API route attachment boundaries within your ingress controllers. |
| `athanor.io/cert-scope` | `public` | Categorizes generated TLS secrets for ingress controllers and secret-reloader sidecars (`internal`, `public`). |

### B. Storage & Lifecycle (Longhorn & Operator Backups)
| Key | Example | Strategic Purpose |
| :--- | :--- | :--- |
| `athanor.io/backup-policy` | `daily` | Hooks into backup scheduler crons for VolumeSnapshotting. |


### C. Telemetry & Observability (VictoriaMetrics Stack)
|**Key**|**Example**|**Strategic Purpose**|
|---|---|---|
|`athanor.io/scrape`|`"true"`|Global target discoverability indicator for `VMAgent` (`VMServiceScrape`).|
|`athanor.io/probe`|`"blackbox"`|Target discoverability key for synthetic uptime checks via `VMProbe`.|
|`athanor.io/scrape-port`|`"9000"`|Overrides scrape/probe port definitions for non-standard exporters.|
|`athanor.io/telemetry-path`|`"/metrics"`|Instructs `VMAgent` to seek alternative endpoint targets.|
|`athanor.io/log-format`|`"json"`|Instructs Loki parsing pipelines on parsing rules.|
|`grafana_dashboard`|`"1"`|Intercepted by Grafana sidecars to auto-import dashboard JSON configmaps.|

