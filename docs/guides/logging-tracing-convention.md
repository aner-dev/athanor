# Logging / tracing convention — the three tiers and how to onboard

This is the human-facing convention for workload telemetry. The pipeline
reference is [observability-stack.md](observability-stack.md) (metrics/alerts
lane); this file answers the narrower question: **what does a workload have to
do to be observable, and what is automatic?**

Language matches `observability-stack.md`: central `VMAgent` → `VMSingle`
pull model, `athanor.io/*` discovery labels, per-app `base/observability/`
opt-in files.

## The three tiers

### Tier 1 — Logs are automatic (zero app changes)

Workloads log to **stdout**; the node-level OpenTelemetry Collector
(`DaemonSet`, `apps/observability/otel-collector/base/helm-release.yaml:21`)
picks up every pod log via the `filelog` receiver
(`apps/observability/otel-collector/base/helm-release.yaml:112-116`,
`include: /var/log/pods/*/*/*.log`) and ships it to VictoriaLogs over OTLP
(`otlphttp/victorialogs`,
`apps/observability/otel-collector/base/helm-release.yaml:163-166`).

Evidence this costs apps nothing:

- No workload carries log-shipper volumes: the only `filelog` host mounts in
  the repo are the Collector's own
  (`apps/observability/otel-collector/base/helm-release.yaml:27-31`).
- The convention is "log to stdout and you are collected": e.g.
  `apps/forgejo-runner/README.md:65` documents `Daemon logs to stdout`.

You do **not** add a log shipper, sidecar, or volume to a new workload. Ever.

### Tier 2 — Metrics are declarative (expose `/metrics`, drop the scrape files)

Metrics are **not** automatic: the app must expose a `/metrics` endpoint and
declare the scrape. Pattern (live example
`apps/forgejo/base/observability/scrape-service.yaml:4-20`): a
`VMServiceScrape` labeled `athanor.io/scrape-target: service` selecting the
app `Service` by label, endpoint `port` by **name**, `path: /metrics`.

If the app exposes no `/metrics`, that is a declared absence, not a broken
scrape: say so in the workload README and skip the scrape file (the
[scrape-contract](../conventions/scrape-contract.md) FAIL/UNKNOWN vocabulary
distinguishes "no target declared" from "target declared but unresolvable —
see `tests/observability/expected-targets.yaml`).

### Tier 3 — Traces are opt-in ONLY

There are **zero OTLP emitters in workload namespaces today**: every OTLP
reference under `apps/` lives in the observability platform itself
(`apps/observability/otel-collector`, `apps/observability/victorialogs`,
`apps/observability/victoriatraces` — Collector pipelines, CNPs, rules), not
in any served workload. Say this loudly:

> **Without app-side SDK instrumentation, no Collector can fabricate spans.**
> The `traces` pipeline
> (`apps/observability/otel-collector/base/helm-release.yaml:172-177`)
> only forwards OTLP spans an app actually emits. No SDK in the app ⇒ no
> spans in VictoriaTraces, by design, not by misconfiguration. Do not "fix"
> an empty traces view by touching the Collector — instrument the app first.

## S1 — Retention (decided)

Per the ODD decision (`odd/tasks/observability-docs.md:7`, answer `1: B`):

| Store | Retention |
|---|---|
| VictoriaLogs (VL) | **30d** |
| VictoriaTraces (VT) | **7d** |

Implementation pointers: VL
`apps/observability/victorialogs/base/helm-release.yaml:17-24`
(`retentionPeriod`, 10Gi on `longhorn-strict-local`); VT
`apps/observability/victoriatraces/base/helm-release.yaml:24-36`
(`retentionPeriod: "7d"` + `retentionDiskSpaceUsage: "10GiB"`, chart-managed
PVC). If a value file disagrees with the table above, the table (S1 decision)
wins — file a drift report, do not edit this doc to match the drift.

> **OPEN DRIFT 2026-10-30:** live `retentionPeriod` is `7d`
> (`helm-release.yaml:17-18`) vs the 30d decided above. The values bump
> 7d→30d is a manifest change needing 48h disk evidence — tracked as soak
> follow-up, NOT fixed here.

## S2 — Log format: JSON preferred, plain tolerated

**Prefer JSON, tolerate plain text.** Rationale: most `*arr`/media-style apps
log unstructured text; making JSON mandatory would block onboarding those
workloads entirely. Structured logs are cheaper to query (no regex parsing in
VL), so new first-party code under `src/` SHOULD log JSON — but a workload is
never rejected from the logs pipeline for logging plain text.

Which workloads log what is tracked, not gated: the JSON-inventory SIGNAL gate
(reports JSON vs non-JSON per workload, `continue-on-error`, promotion
condition written next to it) is owned by T6 of
`odd/tasks/observability-docs.md:23`. This file does not duplicate its report.

## S3 — Sampling: taught from zero

**What head-based sampling is.** The sampling decision is made when a trace
*starts* (at the head): each new trace is kept with probability *p* and
dropped with probability *1 − p*, before any span leaves the app. The opposite
is tail-based sampling (decide after seeing the whole trace — needs a central
gateway that buffers everything first).

**Why 10%.** Three forces, all documented in the Collector config
(`apps/observability/otel-collector/base/helm-release.yaml:156-161`):

1. **Cost × volume.** Every kept span is stored in VictoriaTraces on a
   single node's disk. Unsampled traces from even one chatty workload fill
   that disk; the Jaeger-Badger `>5GiB` lesson applies to every backend.
2. **Tail-latency signal preserved.** A uniform 10% keeps slow/failed traces
   in the same proportion they occur — enough to see p99 behavior, dashboards,
   and exemplars without keeping all 100%.
3. **Bounded single-node disk.** 10% × single-node traffic fits the VT
   `10GiB` cap (`apps/observability/victoriatraces/base/helm-release.yaml:29`)
   with headroom. No central gateway exists by decision (same file,
   `apps/observability/otel-collector/base/helm-release.yaml:156-159`) —
   tail-sampling stays a scope-proposal with evidence, not a default.

**When to use the per-workload override.** Low-traffic workloads (cronjobs,
admin UIs, debug sessions) where 10% means "zero traces for hours": raise the
percentage (up to 100%) on that workload's SDK sampler only, and note it in
the workload README. High-traffic workloads keep the 10% default.

**Deferral.** This policy defers refinement to the soak verdict **2026-11-02**
(VictoriaTraces soak, Jaeger-primary vs Tempo-trial — see
`apps/observability/victoriatraces/base/README.md:39-46`). Do not relitigate
the percentage before the soak data lands.

## Onboarding Definition of Done (new workload)

Normative files — linked, not duplicated:

- [namespace-label-contract.md](namespace-label-contract.md) — which labels
  may sit on `namespace.yaml`.
- [scrape-contract.md](../conventions/scrape-contract.md) — inner scrape
  layers (workload → Service → selector → port **name**).
- [labels-taxonomy.md](labels-taxonomy.md) — every label key, its status, and
  who consumes it.

Checklist:

- [ ] **Namespace labels.** `athanor.io/network-zone` MANDATORY
  (`namespace-label-contract.md:§2`); `athanor.io/metrics-scrape: "true"` iff
  the namespace opts into scrape gating (distinct from pod-level
  `athanor.io/scrape-target` — same file, §2 anomalies note).
- [ ] **Scrape lane.** `/metrics` exposed + `VMServiceScrape`
  (`athanor.io/scrape-target: service`) in `<app>/base/observability/`, or
  absence declared in the README. Selector matches the Service labels; port
  matched by NAME ([scrape-contract](../conventions/scrape-contract.md), §1);
  `apps/forgejo/base/observability/scrape-service.yaml:4-20` as mold).
- [ ] **Pod lane (exporters/agents only).** `VMPodScrape` iff the target is a
  pod without a fronting Service — Collector precedent:
  `apps/observability/otel-collector/base/observability/scrape-pod.yaml`.
- [ ] **Probe lane.** `athanor.io/probe: blackbox` on the Service +
  `VMProbe` entry iff the workload needs blackbox HTTP checks — VL precedent
  `apps/observability/victorialogs/base/observability/probe.yaml`, scrape
  precedent `apps/observability/victorialogs/base/observability/scrape-service.yaml` in the same directory.
- [ ] **CNP lanes incl. kubelet.** Workload CNP admits scrape/probe ingress
  from the observability plane (precedent
  `apps/observability/victorialogs/base/networking/cnp.yaml`); kubelet
  scrapes stay central
  (`infrastructure/controllers/extended/observability/victoriametrics/base/observability/scrapes/node/kubelet-scrapes.yaml:1-23`)
  — never redeclare per-app.
- [ ] **PSS tier tree.** Default `restricted`
  (`apps/observability/victorialogs/base/namespace.yaml:9-12`); `privileged`
  ONLY with node-access justification — precedents: node-exporter
  (`infrastructure/controllers/extended/observability/node-exporter/base/namespace.yaml:14-17`,
  needs host `/proc`+`/sys`) and the otel-collector filelog DaemonSet
  (`apps/observability/otel-collector/base/namespace.yaml:15-18`:
  hostPath log mounts inherent, baseline proven insufficient live). Size the workload via
  [hardware-limits](../conventions/hardware-limits.md) tiers
  (Pequeño/Mediano); Collector = Pequeño, VL = Mediano.
- [ ] **Dashboard ownership.** The workload author owns a Grafana dashboard
  (or records "no dashboard — <reason>" in the workload README). No shared
  dashboard ConfigMaps exist yet (see Open gaps).

## Verifying the pipeline by effect (do this before trusting an empty panel)

Tier 1 being automatic does not mean it is working. On 2026-11-26 this pipeline had been storing
**zero** rows cluster-wide for days while every query answered `200` with an empty body. Ask the
store, not the workload:

```bash
# does anything arrive, and does anything persist?
kubectl -n victorialogs port-forward svc/vlogs-server 19430:9428 &
curl -s http://127.0.0.1:19430/metrics | rg 'vl_http_requests_total'
curl -s -G 'http://127.0.0.1:19430/select/logsql/query' --data-urlencode 'query=_time:1h | stats count()'
# then the workload's own lines
curl -s -G 'http://127.0.0.1:19430/select/logsql/query' --data-urlencode 'query=_time:15m namespace:<ns> | stats count()'
```

Three failure shapes, each measured, each with its own tell:

| Shape | Tell | Fix locus |
|-------|------|-----------|
| Exporter aimed at a Service that does not exist | `vl_http_requests_total` = 0 everywhere | the collector's exporter `endpoint` host, verified against `kubectl -n victorialogs get svc` |
| Exporter aimed at a **doubled** path | same zero: `otlphttp` APPENDS `/v1/logs`, so the endpoint must be the prefix only | the collector's exporter `endpoint` path |
| Collector cannot read `/var/log/pods` | zero, and no error anywhere: the receiver produces no records at all | the collector's `securityContext` (`/var/log/pods` is `drwxr-x--- root root`; ADR-096 Amendment 2026-11-26) |

`start_at: end` on the filelog receiver means a restart only captures lines written **after** it.
A workload that logs nothing for an hour reads as zero rows and is not a defect — check
`kubectl -n <ns> logs deploy/<app> --since=1h | wc -l` before concluding anything.

Known cosmetic gap, recorded not fixed: workloads that emit ANSI colour codes (the simplex `smp`
daemon writes `\u001b[0;1;32m` prefixes) store that garbage verbatim. The fix is a `NO_COLOR` /
`TERM=dumb` env on the workload, which is a workload decision.

## Open gaps (owner files, not this doc)

| Gap | Owner |
|---|---|
| VL/VT backup lane (metrics has daily `vmbackup` to `s3://athanor-backups/victoriametrics` per `observability-stack.md:Topology`; logs/traces have none yet) | T4-deferred; VL backup track `odd/tasks/victorialogs-backup-lane.md` |
| Dashboard ConfigMaps: none exist outside vendored Cilium chart dashboards — workload dashboards are author-owned and unprovisioned | This checklist (`Dashboard ownership` row above); provisioning decision pending |
| Log-format inventory gate (S2 SIGNAL: which workloads log JSON vs not) | T6, `odd/tasks/observability-docs.md:23` |
| RustFS OTLP metrics wiring (RustFS exposes no `/metrics`; 100% OTel-collector-oriented per S6) | T7, `odd/tasks/observability-docs.md:24` |
