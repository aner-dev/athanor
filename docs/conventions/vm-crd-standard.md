# VM CRD Standard (VictoriaMetrics Operator)

Pilot-backed normative convention for every VictoriaMetrics custom resource in
this repo: `VMServiceScrape`, `VMPodScrape`, `VMProbe`, `VMRule`,
`VMAlertmanagerConfig` (+ `VMNodeScrape`, same lane). Census and rot evidence:
`odd/tasks/forgejo-ci.md` T0/L5. Selector SSOT: ADR-063
(`docs/adr/063-scrape-label-selector-standard.md`, Proposed) and the taxonomy
v4.4 (`docs/guides/labels-taxonomy.md`). Mechanical gates:
`scripts/check-scrape-labels.sh`, `scripts/check-vmrules.sh`
(baseline `tests/observability/rule-baseline.yaml`, inventory
`tests/observability/expected-targets.yaml`).

## 1. Naming (cite, do not duplicate)

Object names follow `docs/conventions/naming-decisions-log.md`
§"Observability Domain Standardization": no cluster prefix, named after the
microservice engine function — `<app>-scrape` (`VMServiceScrape`),
`<app>-pod-scrape` (`VMPodScrape`), `<app>-probe` (`VMProbe`),
`<app>-rules` (`VMRule`). That log is the naming SSOT; this document never
renames, only constrains shape. Kustomization is the label SSOT (ADR-045):
never duplicate label declarations in resources.

## 2. Discovery contract (the rendezvous both sides must keep)

The live VMAgent selectors (`infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/vmagent-metrics-collector.yaml`)
and VMAlert rule selector (`infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-engine-vmalert.yaml`) are:

| Lane | Selector (collector side) | Object label (manifest side) |
|---|---|---|
| service scrape | `serviceScrapeSelector: athanor.io/scrape-target: service` | same key/value on every `VMServiceScrape` |
| pod scrape | `podScrapeSelector: athanor.io/scrape-target: pod` | same key/value on every `VMPodScrape` |
| node scrape | `nodeScrapeSelector: athanor.io/scrape-target: node` | same key/value on every `VMNodeScrape` |
| blackbox probe | `probeSelector: athanor.io/probe: blackbox` | same key/value on every `VMProbe` **and** on each probed Service (Helm `service.*.labels` or Service manifest) |
| alert rules | `ruleSelector: athanor.io/rule: "true"` | same key/value on every `VMRule` |

`serviceScrapeNamespaceSelector` / `podScrapeNamespaceSelector` /
`probeNamespaceSelector` / `ruleNamespaceSelector` are all `{}` (all
namespaces): namespace labels such as `athanor.io/metrics-scrape: "true"` are
the RED/Cilium plane and **never** drive VMAgent discovery — the two planes
must never be confused (ADR-063 §4).

> **Retired key.** `metrics.athanor.local/agent: vmagent` (the intent label in
> `naming-decisions-log.md`) is **retired** per ADR-063 §3: present on ~1 of
> 25+ scrapes, selected by nothing. `check-scrape-labels.sh` [2] treats it as
> a mismatch by definition. Do not add it to new manifests; the naming log
> keeps it as history. This standard cites the log for *names* and overrides
> it for *selector labels* — that is the explicit correction, not drift.

## 3. Shape per kind

House reference: `apps/forgejo/base/observability/` (scrape + probe + rule),
`apps/atuin/base/observability/` (app-template service labels +
`athanor.io/probe: blackbox` on the Service).

- **VMServiceScrape.** `spec.selector.matchLabels` against the target
  Service's labels; `endpoints[]`: named `port` (must exist on that Service),
  `path: /metrics`, `interval: 30s` (15s only for high-churn exporters e.g.
  scrape-pod openbao — measured; 1m/5m acceptable for rules-side slow lanes,
  never for app scrapes without a recorded reason). `scheme` must match what
  the port serves (forgejo serves HTTPS-only on :3000 — plain-HTTP scrape
  died with 400; see the comment in `forgejo-scrape`). Standard relabels:
  `job: <app>`, `instance` from `__meta_kubernetes_pod_name`,
  `kubernetes_namespace` passthrough; drop `^(go|promhttp|net_http_).*$`
  high-cardinality series. Every scrape MUST bind: selector + port name must
  agree with an in-repo Service definition (scrape-contract §2 layers 3–4);
  chart-owned Services are UNKNOWN and must be registered in
  `tests/observability/unknown-allowlist.yaml` with reason/owner/expiry —
  never silently shipped (`check-scrape-labels.sh` [5]).
- **VMPodScrape.** Same lane label with value `pod`; same interval/path
  defaults. Use only when no Service fronts the pods; otherwise prefer
  `VMServiceScrape` (one lane per target, never both — the B2 double-scrape
  ban: cf. `disableSelfServiceScrape` comments on VMAgent/VMAlert).
- **The target needs TWO labels, and they are not the scrape's.** Creating the
  scrape object and labelling the Service is not enough — measured on the Ente
  lane 2026-11-25, three PRs for what one sentence would have avoided:
  - the **backing pod** must carry `athanor.io/scrape-target: service` (or `pod`
    for the pod lane). `ccnp-vmagent-egress` selects the pod, so a label only on
    the Service leaves the scrape `EGRESS DENIED` at the vmagent side and **no
    series at all**;
  - the **namespace** must carry `athanor.io/metrics-scrape: "true"`.
    `ccnp-metrics-target-ingress` gates on the namespace label, so without it the
    series **exists and reads `up == 0`** while the target silently drops the SYN
    and `/metrics` serves fine from inside the pod.

  The two failure modes look different on purpose, and neither appears in
  `helm template` output: "no series" is the pod lane, "series at 0" is the
  namespace gate. Prove a new scrape by `up{job="<app>"} == 1`, never by the
  object being `operational`.
- **VMProbe.** `module: http_2xx` default; `tcp_connect` **only** with a
  recorded TLS-only reason (forgejo :3000 serves TLS-only — an HTTP probe
  would fail-closed on theater; socket-accept + a caveat comment, revert
  tracked). `vmProberSpec.url` is the pinned
  `blackbox-exporter.blackbox-exporter.svc.cluster.local:9115`
  (`fullnameOverride: blackbox-exporter` — see naming log 2026-10-16; never
  point at the truncated chart default). `interval: 30s`,
  `scrapeTimeout: 5s`. Targets via `targets.kubernetes` (service discovery),
  **never** `staticTargets` with dead DNS. Every lane-key target must resolve
  to ≥1 in-repo service definition in the target namespace
  (`check-scrape-labels.sh` [4]).
- **VMRule.** One group per app (`<app>.alerts`), `interval: 30s`,
  group label `alertgroup: apps` (closed enum — `check-vmrules.sh` C3).
  Down-rules on `up{job="X"} == 0` MUST carry the `absent(up{job="X"})` arm
  for the same job plus a static `labels: {job: "X"}` (C1/C2 — the bare
  `up == 0` cannot fire when the series disappears; 40 legacy violations sit
  in `rule-baseline.yaml`, new ones FAIL the gate). Alert names unique
  repo-wide (C4). Every inventory job (`expected-targets.yaml`) needs a down
  rule (C5).
- **VMAlertmanagerConfig.** Single instance
  (`infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml`); per-app routing
  goes through `alertgroup` labels + receiver routes, never a second config.
- **VMNodeScrape.** Lane value `node`; kubelet/cAdvisor jobs only.

## 4. Forbidden rot class (gate-backed, not advisory)

1. **Probes against nonexistent DNS** — the 2026-10-16 blackbox class
   (22 objects, since fixed via `fullnameOverride`); the 2026-10-25 recount
   (L5) marks the "22 dead-DNS" claim STALE — all 18 VMProbe files use
   `targets.kubernetes` today. New `staticTargets` with unresolvable DNS fail
   review on sight.
2. **Committed empty manifests** — the runner's 0B `service-scrape.yaml` /
   `rule.yaml` / 1B `probe.yaml` + `#TODO: PENDING` in its kustomization is
   the reference specimen: namespace labelled for scrape, zero coverage.
   Never commit a placeholder scrape/probe/rule; see §5 for the honest
   alternative when a lane has no target.
3. **Retired/reserved lane keys in active use** — `metrics.athanor.local/agent`,
   `athanor.io/scrape`, `scrape-target: probe`, `scrape-port`,
   `telemetry-path` (`check-scrape-labels.sh` [2], taxonomy v4.4).
4. **Theater endpoints** — a scrape against a port that serves nothing, or a
   probe against a socket that listens to nothing, produces failing targets
   that page on fiction. Absence of a target is documented (§5), never
   probed.

## 5. Headless-daemon exception (rules-only pilot)

A workload with **no HTTP listener** gets **no `VMServiceScrape` and no
`VMProbe`** — there is no port to scrape and no socket to accept, and §4.4
forbids inventing one. The pilot is rules-only over already-scraped
infrastructure planes (kubelet/cAdvisor via the kubelet scrapes,
`kube-state-metrics` via `infrastructure/controllers/extended/observability/victoriametrics/base/observability/scrapes/control-plane/cluster-services-scrape.yaml`),
plus the CI-loop diagnostic step reads runner resources from those same
planes before assuming a bug. Reference pilot:
`apps/forgejo-runner/base/observability/rule.yaml` (headless CI daemon —
`helm-release.yaml` PROBE EXEMPTION: no httpGet by design). If the workload
later gains a metrics endpoint, the scrape/probe land with it in the same
change; until then the kustomization TODO stays as the honest marker.

## 6. Live field ownership (who writes what)

`kubectl get <cr> -o yaml` HIDES `managedFields` (stripped since k8s 1.21)
— always pass `--show-managed-fields`, or a forensics read proves nothing.
Measured 2026-11-26 on every `VMProbe` (`odd/tasks/extra-fallout.md` T3):

| Manager | Operation | Owns | Is |
|---|---|---|---|
| `kustomize-controller` | Apply | `f:spec` (all of it) | Flux, the spec SSOT |
| `app` | Update | `f:status` only (conditions/observedGeneration) | victoria-metrics-operator binary (distroless `/app` user-agent), status writer |

A manager literally named `app` touching a VM CR is the operator's status
write, NOT a spec fight — do not chase it as an out-of-band applier. A real
fight would show `app` owning `f:spec` with `time` advancing on the Flux
reconcile cadence; that was disproven live (spec untouched, `module` stayed
as Flux rendered it).
