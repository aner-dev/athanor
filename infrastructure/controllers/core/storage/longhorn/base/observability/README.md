# Longhorn Observability Stack — Architectural Rationale

This directory (`infrastructure/controllers/storage/longhorn/base/observability/`) contains the production-grade VictoriaMetrics Custom Resource Definitions (CRDs) designed to monitor, alert on, and probe the Longhorn distributed block storage engine.

---

## 1. Architectural Overview & Failure Domains

Generic cluster-wide alerts (such as `up == 0`) fail silently when applied to distributed storage. A stateful storage engine like Longhorn can experience engine stalls, volume degradation, snapshot inflation, or S3 backup target disconnects while container health checks remain green (`up = 1`).

To capture both control plane and data plane health, our VictoriaMetrics stack divides monitoring into **three granular operational layers**:

```

```
                          +---------------------------------------+
                          |      Athanor VictoriaMetrics          |
                          +---------------------------------------+
                              /               |               \
                             /                |                \
                            v                 v                 v
                   +----------------+ +---------------+ +---------------+
                   |  VMServiceScrape | |    VMRule     | |    VMProbe    |
                   +----------------+ +---------------+ +---------------+
                           |                  |                 |
                   (Internal Metrics)  (Alert Engine)    (Synthetic Probes)
                           |                  |                 |
                           v                  v                 v
                    +-------------+    +-------------+   +-------------+
                    | /v1/metrics |    | State Engine|   | HTTP/TCP UI |
                    +-------------+    +-------------+   +-------------+
                           \                  |                 /
                            \                 |                /
                             +----------------+---------------+
                                              |
                                              v
                                 +--------------------------+
                                 |  Longhorn Storage Engine |
                                 +--------------------------+
```

```

1. **`VMServiceScrape` (Internal Telemetry Acquisition):** Direct metric scraping from Longhorn's `/v1/metrics` endpoints.
2. **`VMRule` (Proactive Alerting State Engine):** Custom Prometheus Rules evaluating volume robustness, storage pool capacity, and CSI driver health.
3. **`VMProbe` (Synthetic Endpoint Validation):** Blackbox network layer probes verifying internal HTTP/TCP service reachability via Blackbox Exporter.

---

## 2. Manifest Breakdown & Design Rationale

### A. Telemetry Ingestion: `scrape-service.yaml` (`VMServiceScrape`)

* **Target:** Service `longhorn-backend` on port `manager` (`/v1/metrics`).
* **Design Decision — `honorLabels: true`:**
  Longhorn's internal metrics expose native tags like `volume`, `node`, and `pvc`. Enabling `honorLabels` prevents VictoriaMetrics from overwriting internal storage metric attributes with scraper metadata.
* **Design Decision — Preserving Go Runtime Metrics:**
  Unlike general application workloads where high-cardinality Go metrics (`go_gc_*`, `promhttp_*`) are dropped via `metricRelabelConfigs` to reduce storage cost, **Longhorn retains all Go metrics**. Storage engine memory leaks or goroutine deadlocks must be caught at the runtime layer before causing filesystem read-only locks.

### B. State Analysis & Alerting: `alerts-longhorn.yaml` (`VMRule`)

Divided into 4 core risk categories aligned with single-node NVMe constraint profiles (`defaultReplicaCount: 1`, `storageMinimalAvailablePercentage: 10`):

1. **Manager Control Plane (`longhorn.manager.alerts`):** Immediate alert if the CSI provisioner or backend engine crashes (`up{job="longhorn-backend"} == 0`).
2. **Volume Robustness (`longhorn.volume.alerts`):** Traps volume states (`faulted` / `degraded`). In a single-replica environment, a degraded volume indicates physical NVMe I/O friction or unmounted mounts before pods freeze.
3. **Storage Pool Pressure (`longhorn.storage.alerts`):** Alerts when available pool disk space drops below **15%**. This provides a 5% operational safety window *before* Longhorn enforces its hard 10% minimal available limit and rejects PVC creation.
4. **Backup Target Sync (`longhorn.backup.alerts`):** Detects connectivity losses between Longhorn snapshots and the Garage S3 backup repository (`longhorn_backup_target_available == 0`).

### C. Synthetic Reachability: `probe-longhorn.yaml` (`VMProbe`)

* **Target:** Service `longhorn-frontend` on namespace `longhorn-system`.
* **Design Decision — Dedicated Label Matching:**
  Uses explicit selection (`app: longhorn-ui`) rather than generic Helm selectors to guarantee discovery across chart releases.
* **Taxonomy Compliance:**
  Labeled with `athanor.io/role: storage` in compliance with Athanor Metadata Taxonomy v3.2 for centralized Grafana dashboard routing.

```

