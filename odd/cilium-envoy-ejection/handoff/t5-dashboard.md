# T5 handoff — dashboard + runbook (S8, partial: item 5 of S6's list)

Scope delivered: the operator-visible half of "5. DASHBOARD + RUNBOOK" — a
file-provisioned dashboard for the three upstream counters plus the counter→arc
pointer from each alert to its triage step. The calibration decision (T3) and
the 1-minute class decision (T4) are untouched here.

## 1. Dashboard — `uid: gateway-envoy-upstream`

`apps/observability/grafana/base/helm-release.yaml:977-1086` — new key
`dashboards.default.gateway-envoy-upstream`, title "Gateway Envoy upstream",
`schemaVersion: 39`, 4 `timeseries` panels, `time.from: now-6h`, templating
`datasource` var resolved by name (`${datasource}`, no UID invented).

| Panel | Expr source | Question answered |
|---|---|---|
| Refused requests — no healthy upstream | `envoy-upstream-rules.yaml` `CiliumGatewayUpstreamNoneHealthy` expr, copied verbatim | Is the Gateway refusing requests because every endpoint in this cluster is unhealthy? (a refusal, never an attempted connect) |
| Upstream 5xx — backend answered an error | `...CiliumGatewayUpstream5xxRateHigh` expr, copied verbatim | Is the backend behind this Gateway cluster answering 5xx? (upstream leg, not the downstream arm in `cilium-rules.yaml`) |
| Upstream connect failures — SYN never completed | `...CiliumGatewayUpstreamConnectFail` expr, copied verbatim | Are Envoy's SYNs to the backend never completing? (the counter whose absence hid the 2026-11-02 stall) |
| envoy metrics scrape heartbeat | `up{job="cilium-envoy"}` (per task: heartbeat is the raw series; the rule's `== 0 or absent(...)` arm would turn the panel into a 0/1 boolean and lose per-pod identity) | Is envoy metrics collection alive? An empty or 0 panel means every `envoy_*` panel above is blind by construction |

Shape decisions, each against `docs/guides/grafana-dashboards.md`:

- `legendFormat: {{envoy_cluster_name}}` on the three counter panels (identity
  label, not internal series name); `{{instance}}` on the heartbeat, where
  `instance` is relabelled to the `cilium-envoy` pod name by
  `scrapes/scrape-envoy.yaml`.
- Units: `reqps` for the three `rate()` panels, `short` for the binary
  heartbeat.
- **No threshold lines anywhere.** `fieldConfig.defaults` carries `unit` only —
  no `thresholds` block, per guide rule 5 (no measured baseline exists yet;
  T3 is the step that would earn one). The `> 0` / `> 0.005` in the copied
  exprs are the rules' own *filters*, not panel threshold decorators.
- Expr fidelity: the rule exprs are multi-line YAML block scalars; they are
  copied token-for-token on one line. Matcher, `sum by` grouping, `[3m]`
  window and comparison operator are unchanged — verified by
  whitespace-normalised diff against the VMRule (below). The only intentional
  deviation is the heartbeat panel, explained in the table.
- Time window `now-6h`: the 2026-11-11 episode lasted ~1 minute; `now-24h`
  flattens it.

## 2. Validation (offline, from the worktree root)

```
$ mise exec -- bash scripts/validate-kustomize.sh apps/observability/grafana
---
PASS: 5 | FAIL: 0 | SKIP (empty): 0

$ mise exec -- bash scripts/validate-kubeconform.sh apps/observability/grafana
---
Rendered 5 overlays into one bundle.
Summary: 24 resources found parsing stdin - Valid: 24, Invalid: 0, Errors: 0, Skipped: 0
PASS: 5 overlays | SKIP (build): 0 | SKIP (empty): 0

$ mise exec -- bash scripts/validate-kubelinter.sh apps/observability/grafana
kube-linter 0.8.3 (config: .kube-linter.yaml)
SKIP (HelmRelease CR, opaque to workload linting): apps/observability/grafana/base/helm-release.yaml
Raw manifests: 8 files | Vendored charts: 0 dirs
KubeLinter 0.8.3

No lint errors found!
---
---
kube-linter: CLEAN (validator exit 0)
PASS (clean): 8 | FAIL (findings): 0 | SKIP (HelmRelease): 1 | SKIP (kustomization.yaml): 5 | charts linted: 0
```

Structure proof (a `json: |` block is a string to kustomize/kubeconform, so the
dashboard JSON itself is checked separately — `yq -o=json` the values, then
`jq` each dashboard's `json` field):

```
--- all dashboard json blocks parse as JSON:
ci-jobs: valid JSON, uid=ci-jobs, panels=5, schemaVersion=39
gateway-envoy-upstream: valid JSON, uid=gateway-envoy-upstream, panels=4, schemaVersion=39
jev-shadow: valid JSON, uid=jev-shadow, panels=1, schemaVersion=39
llm-usage: valid JSON, uid=llm-usage, panels=8, schemaVersion=39
slo-portfolio-site: valid JSON, uid=slo-portfolio-site, panels=4, schemaVersion=39
victoriametrics-overview: valid JSON, uid=vm-seed-overview, panels=1, schemaVersion=39
--- gateway-envoy-upstream panels:
Gateway Envoy upstream
gateway-envoy-upstream
["cilium","envoy","gateway","upstream"]
{"from":"now-6h","to":"now"}
{"name":"datasource","type":"datasource","query":"prometheus","current":{"selected":true,"text":"VictoriaMetrics","value":"VictoriaMetrics"}}
timeseries | Refused requests — no healthy upstream
   expr: sum by (envoy_cluster_name) (rate(envoy_cluster_upstream_cx_none_healthy{envoy_cluster_name=~"ingress-cluster(-tls)?|.*/cilium-gateway-.*"}[3m])) > 0
   legend: {{envoy_cluster_name}} | unit: reqps | thresholds: false | gridPos: {"h":9,"w":12,"x":0,"y":0} | ds: {"type":"prometheus","uid":"${datasource}"}
timeseries | Upstream 5xx — backend answered an error
   expr: sum by (envoy_cluster_name) (rate(envoy_cluster_upstream_rq_5xx{envoy_cluster_name=~"ingress-cluster(-tls)?|.*/cilium-gateway-.*"}[3m])) > 0.005
   legend: {{envoy_cluster_name}} | unit: reqps | thresholds: false | gridPos: {"h":9,"w":12,"x":12,"y":0} | ds: {"type":"prometheus","uid":"${datasource}"}
timeseries | Upstream connect failures — SYN never completed
   expr: sum by (envoy_cluster_name) (rate(envoy_cluster_upstream_cx_connect_fail{envoy_cluster_name=~"ingress-cluster(-tls)?|.*/cilium-gateway-.*"}[3m])) > 0.005
   legend: {{envoy_cluster_name}} | unit: reqps | thresholds: false | gridPos: {"h":9,"w":12,"x":0,"y":9} | ds: {"type":"prometheus","uid":"${datasource}"}
timeseries | envoy metrics scrape heartbeat
   expr: up{job="cilium-envoy"}
   legend: {{instance}} | unit: short | thresholds: false | gridPos: {"h":9,"w":12,"x":12,"y":9} | ds: {"type":"prometheus","uid":"${datasource}"}
```

Expr fidelity against the VMRule (whitespace-normalised, sorted):

```
CiliumEnvoyScrapeDown
  up{job="cilium-envoy"} == 0 or absent(up{job="cilium-envoy"})
CiliumGatewayUpstream5xxRateHigh
  sum by (envoy_cluster_name) ( rate(envoy_cluster_upstream_rq_5xx{ envoy_cluster_name=~"ingress-cluster(-tls)?|.*/cilium-gateway-.*" }[3m]) ) > 0.005
CiliumGatewayUpstreamConnectFail
  sum by (envoy_cluster_name) ( rate(envoy_cluster_upstream_cx_connect_fail{ envoy_cluster_name=~"ingress-cluster(-tls)?|.*/cilium-gateway-.*" }[3m]) ) > 0.005
CiliumGatewayUpstreamNoneHealthy
  sum by (envoy_cluster_name) ( rate(envoy_cluster_upstream_cx_none_healthy{ envoy_cluster_name=~"ingress-cluster(-tls)?|.*/cilium-gateway-.*" }[3m]) ) > 0
PANEL
  sum by (envoy_cluster_name) (rate(envoy_cluster_upstream_cx_connect_fail{envoy_cluster_name=~"ingress-cluster(-tls)?|.*/cilium-gateway-.*"}[3m])) > 0.005
PANEL
  sum by (envoy_cluster_name) (rate(envoy_cluster_upstream_cx_none_healthy{envoy_cluster_name=~"ingress-cluster(-tls)?|.*/cilium-gateway-.*"}[3m])) > 0
PANEL
  sum by (envoy_cluster_name) (rate(envoy_cluster_upstream_rq_5xx{envoy_cluster_name=~"ingress-cluster(-tls)?|.*/cilium-gateway-.*"}[3m])) > 0.005
PANEL
  up{job="cilium-envoy"}
```

## 3. Runbook verdict — `.agents/skills/gateway-upstream-triage/SKILL.md`

The skill already owned step 1b (counter → mode → arc decision table) but
carried **no pointer from an alert name to a step**: nothing in it named
`CiliumGatewayUpstreamNoneHealthy`, `...5xxRateHigh`, `...ConnectFail` or
`CiliumEnvoyScrapeDown`, so an on-call arriving from a page had no bridge to
the ladder. Added 13 lines at `:67-79` (inside step 1b's continuation, before
step 2): a 4-row table mapping each alert to its 1b row / arc, the one-line
rule-file path, and a pointer to the new dashboard. `CiliumEnvoyScrapeDown`
maps to **no** step on purpose — it is a collection defect, not a datapath
symptom, and saying so is the point (the "empty is not healthy" doctrine).

No existing step was reworded; the counter→arc table and hard rules are
untouched. Wording stays Spanish like the rest of the skill (the alert names
and the rule path are identifiers).

## 4. Per-item verdict

| Item | Verdict |
|---|---|
| Dashboard shape | PASS — new key with mandatory `uid`, `${datasource}` by name, one question per panel, identity `legendFormat`, units match signal (`reqps`/`short`), no threshold lines, exprs verbatim from the VMRule |
| Validation | PASS — kustomize 5/5, kubeconform 24/24 valid, kube-linter clean (HelmRelease CR is an opaque SKIP by design); all 6 dashboard JSON blocks parse |
| Runbook | PASS — pointer block added (13 lines) because no alert→step mapping existed |

## 5. Open issues / not claimed here

- **No live render.** Nothing proves the panels *draw* (datasource name
  resolution, `${datasource}` templating at runtime) — that is an L6-style
  live check and outside this bounded writer's authority. Nearest honest
  proof: `curl` Grafana `/api/dashboards/uid/gateway-envoy-upstream` after the
  next reconcile.
- **Expr fidelity is textual, not evaluated.** Panel 1 keeps the rule's
  `> 0` filter, so a healthy state renders an *empty* panel. That is faithful
  to the rule and the guide's "one question per panel", but it means empty is
  only readable next to panel 4 — stated in the panel description, and worth a
  second look if the owner would rather see zero-valued lines.
- **T3/T4 untouched.** No threshold was added (no measured baseline exists),
  so the calibration decision does not get pre-empted by a dashboard colour.
- Scratch: two `mktemp -d` directories under `/tmp` hold only
  `yq`/`jq` intermediate JSON (`/tmp/gpol3tbL/...`); nothing was written inside
  the worktree except the three listed files.
