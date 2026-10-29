# New-Workload Observability Standard

- **Status:** decided 2026-10-29 (ODD `odd/tasks/observability-rationale.md` T3).
- **Method:** assemble RECORDED lanes (convention + live precedents), CREATE
  only the undecided. Anything without file evidence is marked ABSENT, not invented.
- **Base convention:** [logging-tracing-convention.md](logging-tracing-convention.md)
  (three tiers + onboarding DoD) — this file adds the lane table, the
  dashboard-as-code decision, worked example, and gap owners. Normative
  details stay in the convention; this file links, never duplicates.

## Lane table (one row per concern)

| # | Lane | Rule | Precedent |
|---|---|---|---|
| 1 | Logs | stdout only. No shipper, sidecar, or volume — ever | convention Tier 1; collector `helm-release.yaml:21-31,112-116` |
| 2 | Metrics present | expose `/metrics` + `VMServiceScrape` (`athanor.io/scrape-target: service`, port matched by NAME) in `<app>/base/observability/` | `apps/forgejo/base/observability/scrape-service.yaml:4-20` |
| 3 | Metrics absent | **declare absence** in workload README, skip the scrape file (FAIL/UNKNOWN vocabulary distinguishes undeclared vs unresolvable) | convention Tier 2; `tests/observability/expected-targets.yaml` |
| 4 | Pod lane | `VMPodScrape` iff target is a pod without fronting Service (exporters/agents only) | collector `scrape-pod.yaml` |
| 5 | Probe lane | `athanor.io/probe: blackbox` + `VMProbe` iff blackbox HTTP checks needed | VL `probe.yaml`; convention DoD |
| 6 | Traces | opt-in: app-side SDK emitting OTLP to `:4317`/`:4318`; 10% head default, up to 100% per-workload SDK override for low-traffic/debug (noted in README) | convention Tier 3 + S3 |
| 7 | CNP lanes | workload CNP admits scrape/probe ingress from observability plane; kubelet scrapes stay central, never redeclared per-app | VL `cnp.yaml`; kubelet-scrapes central |
| 8 | DNS lane | **ABSENT as a decision:** no per-workload DNS furniture is recorded anywhere (zero hits in convention + scrape-contract). Default: none — platform DNS (Blocky split-horizon) is platform-level, not per-workload | — (recorded gap, not a rule) |
| 9 | PSS | `restricted` default; `privileged` ONLY with node-access justification | VL `namespace.yaml:9-12`; node-exporter + otel-collector precedents |
| 10 | Storage/backup | metrics-style durability only where decided; VL/VT have NO backup lane (gap owners below) | convention Open gaps |
| 11 | Probes (liveness/readiness) | standard k8s probes per workload (platform does not invent them) | — (ordinary practice, no repo deviation recorded) |
| 12 | Dashboard | author owns a dashboard **or records "no dashboard — reason"** in README (rule); provisioning per §Dashboard-as-code | convention DoD |

## Dashboard-as-code — DECIDED (was three stories)

Stories on the table: (a) ADR-062 ConfigMaps, (b) chart file-provisioned
(Grafana Phase C: ONE VM overview via `dashboards.default.*`), (c) convention
author-owned unprovisioned.

**Decision: (b) + (c) combined — author owns content, provisioning extends the
Phase C file-provisioned pattern; ConfigMaps rejected.** Rationale:

- No shared dashboard ConfigMap exists outside vendored Cilium charts
  (convention:179) — (a) has no consumer system; per
  [labels-taxonomy](labels-taxonomy.md) principle, land the consumer first.
- (b) is live and reviewable (panels query via `${datasource}` template var,
  no UID invention — `apps/observability/grafana/base/helm-release.yaml:113+`).
- (c) is already the normative rule (convention DoD). The decision only adds
  the provisioning vehicle: new workload dashboards ship as chart
  file-provisioned entries, authored by the workload owner, in the same PR as
  the workload.

## Worked example: media-style app without `/metrics`

(navidrome / audiobookshelf class — hypothetical today: neither exists under
`apps/`. The lane, not the app, is the point.)

1. Logs: stdout → collected automatically (lane 1). If plain-text logs:
   tolerated (S2); inventory reports TEXT (lane: S2 gate below).
2. Metrics: no `/metrics` upstream → **lane 3**: README declares
   `metrics: absent (upstream exposes no endpoint)` + no scrape file.
   The scrape-contract FAIL/UNKNOWN vocabulary keeps this green, not red.
3. Traces: no SDK → no spans by design (lane 6). Do NOT touch the Collector.
4. Probes: blackbox `VMProbe` on the HTTP UI port iff uptime checks wanted
   (lane 5). CNP admits probe ingress (lane 7).
5. Dashboard: `no dashboard — upstream exposes no metrics; logs only`
   in README (lane 12), or a logs-only dashboard via Phase C pattern.
6. PSS `restricted`; sizing via hardware-limits tiers (media apps: Mediano
   analog to VL until measured).

## Gap owners (named, not wished)

| Gap | Owner | Status |
|---|---|---|
| VL 7d-live vs 30d-decided drift | VT-soak-verdict step (2026-11-02): needs 48h disk evidence before the 7d→30d bump | OPEN (S2b) |
| JSON-inventory SIGNAL gate | script EXISTS (`scripts/check-log-format-inventory.sh`, exit-0-always SIGNAL); **CI wiring ABSENT** (no `.forgejo/` reference) — owner: prior ODD T6 follow-up, human approves workflow | EXISTS-UNWIRED |
| RustFS OTLP wiring | own future ODD (prior ODD L8/L9: chart switch + Service + CNP + maintenance window); absence is DECIDED, not broken | DEFERRED |
| `athanor.io/log-format` reserved→enforced flip | **future VL parsing-rule consumer** (zero readers today — `labels-taxonomy.md`); stays `reserved-pending` until a query/alert reads the label | NAMED-ABSENT |
| SLOs / burn rates | NO owner (catalog marks ABSENT; first input = soak verdict) | UNOWNED |
| `vt_rows_dropped_total` permanent rule | becomes a rule iff soak keeps VT (verdict step) | CONDITIONAL |
| Per-workload DNS lane | NO record; needs a decision only when a workload actually needs DNS furniture | UNRECORDED |

## Publishability

Names/refs only, never secret material — per
[secret-management §6](homelab-secret-management.md#6-operating-rule-never-dereference-a-live-secret).
Effect-proven examples only (this file cites live precedents, not plans).
