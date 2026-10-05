# Athanor Cluster: Label & Metadata Taxonomy (v3.4)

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
| `app.kubernetes.io/component` | `database` | Distinguishes architectural tiers (`web`, `db`, `cache`, `worker`, `exporter`). |
| `app.kubernetes.io/part-of` | `<composite-app-name>` | Identifies multi-component application suites (e.g., `forgejo`, `flux`). Omitted on independent infrastructure components. |
| `athanor.io/role` | `app` | Functional system categorization (`gateway`, `app`, `operator`, `exporter`, `observability`, `gitops`, `networking`). |

---

## 2. Governance Layer (Flux Orchestrator)

* **Defined in:** `clusters/athanor/05-applications.yaml` or `02-controllers-core.yaml` (using `commonMetadata`)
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

* **Defined in:** Individual resource manifests (e.g., `service.yaml`, `gateway.yaml`, `cnpg-cluster.yaml`, `vmrule.yaml`).
* **Rule:** **NEVER** place these in a base `kustomization.yaml`. They must be applied directly to the specific resources they configure to avoid mutating selectors globally.

### A. Networking & Security (Cilium, Gateway API & PKI)
| Key | Example | Strategic Purpose |
| :--- | :--- | :--- |
| `athanor.io/network-zone` | `observability` | Enforces zero-trust eBPF firewalls via CiliumNetworkPolicies. Enum: [`edge`, `infra`, `observability`, `workloads`]. |
| `athanor.io/gateway` | `internal` | Limits Gateway API route attachment boundaries within your ingress controllers. |
| `athanor.io/cert-scope` | `public` | Categorizes generated TLS secrets for ingress controllers and secret-reloader sidecars (`internal`, `public`). |

### B. Storage & Lifecycle (Longhorn & Operator Backups)
| Key | Example | Strategic Purpose |
| :--- | :--- | :--- |
| `athanor.io/backup-policy` | `daily` | Hooks into backup scheduler crons for VolumeSnapshotting. |

### C. Telemetry & Observability (VictoriaMetrics Stack)
| Key | Example | Strategic Purpose |
| :--- | :--- | :--- |
| `athanor.io/scrape-target` | `service` | Target discoverability key matched by `VMAgent` kind selectors. Closed enum: [`service`, `pod`, `node`] — the value `probe` is retired. The object kind must agree with the value (`VMServiceScrape` ↔ `service`, `VMPodScrape` ↔ `pod`, `VMNodeScrape` ↔ `node`). |
| `athanor.io/probe` | `blackbox` | Lane key matched by `VMAgent` `probeSelector`. Only `VMProbe` objects carrying this label are discovered; the same key on probed `Service` objects lets probe target selectors resolve. |
| `athanor.io/rule` | `"true"` | Target discoverability key for `VMAlert` operator to discover and evaluate `VMRule` CRDs. |
| `athanor.io/scrape-port` | `"9000"` | RESERVED-OR-REMOVED: unreferenced by any selector; do not use on new manifests. |
| `athanor.io/telemetry-path` | `"/metrics"` | RESERVED-OR-REMOVED: unreferenced by any selector; do not use on new manifests. |
| `athanor.io/log-format` | `"json"` | Instructs Loki/Vector parsing pipelines on log structure parsing rules. |
| `grafana_dashboard` | `"1"` | Intercepted by Grafana sidecars to auto-import dashboard JSON ConfigMaps. |

### D. Retired Keys & Red Plane (do not use for discovery)

| Key | Status | Rule |
| :--- | :--- | :--- |
| `athanor.io/scrape` | RETIRED | Single rogue hit migrated to the kind lane (`athanor.io/scrape-target`). Anything still carrying it is a bug. |
| `metrics.athanor.local/agent` | RETIRED | Retired per ADR-063 §3 (the ADR-016 §36 ingestion-label mandate is dead). Anything still carrying it is a bug. |
| `athanor.io/metrics-scrape` | RED PLANE (Cilium-only) | Lives on namespaces; matched only by Cilium ingress/egress rules. It never drives `VMAgent` discovery and must never be confused with the discovery plane. |
