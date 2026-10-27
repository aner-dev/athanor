# Trickster (TSDB cache proxy) — Rejected: No ROI

**Date:** 2026-10-30
**Decision:** NO INSTALL — Over-engineering
**Context:** Homelab single-node K8s (12 vCPU, 28 GB RAM), VictoriaMetrics Single + Grafana

---

## Evidence Collected

### Current Performance (VictoriaMetrics Single)
| Metric | Value | Assessment |
|--------|-------|------------|
| Query latency p99 | **1.9 ms** (p50: 0.32 ms, p90: 0.86 ms) | ✅ Excepcional |
| Grafana API end-to-end | **~6 ms** | ✅ Instantáneo |
| VM Single CPU | 18m / 1000m limit (1.8%) | ✅ Despreciable |
| VM Single RAM | 567 Mi / 2 Gi limit (28%) | ✅ Holgado |
| VM Agent CPU | 30m | ✅ Bajo |
| Node utilisation | 10% CPU, 69% RAM | ✅ 10x headroom |
| Slow queries (`vm_slow_queries_total`) | **0** | ✅ Ninguna |

### Query Volume (6.6h uptime)
- **Total queries:** 34,766
- **Query rate:** ~1.4 qps (87/min)
- **Inserts (promremotewrite):** 86K requests, 158M rows
- **Cache miss rate:** **0.22%** (361K misses / 160M requests)

---

## Why Trickster Adds Zero Value Here

1. **VM Single already has excellent internal caching** — the 0.22% miss rate means >99.7% of index/block accesses hit in-memory caches
2. **Sub-2ms p99 latency** leaves no perceptible room for improvement — Grafana dashboards load in ~6ms end-to-end
3. **Zero slow queries** — no evidence of range-query bottlenecks that Trickster targets
4. **Cluster has massive headroom** — 10x CPU, 1.4x RAM available; no resource pressure to offload
5. **Trickster costs:** extra deployment, extra RAM for its cache, extra failure domain, extra config drift surface

---

## When This Decision Would Change

Re-evaluate if **any** of these thresholds are crossed:
- VM Single p99 query latency > **100 ms** sustained
- `vm_slow_queries_total` > **0** (any slow-query detection firing)
- Cache miss rate > **5%** on index/block caches
- Query rate > **50 qps** sustained
- Node CPU > **70%** or RAM > **85%** attributable to observability plane

---

## References
- [VictoriaMetrics Single spec](/home/aner/workspaces/homelab/infrastructure/controllers/extended/observability/victoriametrics/base/observability/databases/metrics-db-vmsingle.yaml)
- [Grafana datasource config](/home/aner/workspaces/homelab/apps/observability/grafana/base/helm-release.yaml)
- ADR-034 (VictoriaMetrics selection), ADR-047 (S3/RustFS buckets — not applicable here)

---

**Bottom line:** Trickster solves problems this stack doesn't have. Revisit only when measurements demand it.