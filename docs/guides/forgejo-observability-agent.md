# Forgejo observability — agent re-rationalization guide

Scope: everything PR #410 (`feat(observability): diagnose 10s gateway stalls on forgejo`)
and PR #413 (`fix(observability): enroll forgejo pod via postRenderers without touching selector`)
implemented, and why. A fresh agent with zero session context must be able to re-derive
every file change below from the evidence quoted here, without asking the human anything.
Human-didactic companion: `docs/guides/forgejo-observability.md`.

Source specs (canonical, in `main`): `odd/tasks/forgejo-observability.md`,
`odd/tasks/fix-forgejo-probe-enrollment.md`.

## 1. Problem statements (verbatim, do not paraphrase when reasoning)

- P1: `upstream connect error or disconnect/reset before headers. reset reason: connection timeout`
  on `https://forgejo.athanor.local`, lasting ~10 seconds, self-heals on retry.
- P2: is the cluster's observability sufficient to diagnose these downfalls of Forgejo
  and other HTTPRoute services, and is there anything like a DeepSeek/LLM-web status page?
- P3 (post-merge #410): `HelmRelease/forgejo` went
  `Stalled: True | RetriesExceeded | Failed to upgrade after 1 attempt(s)` with
  `Helm upgrade failed ... Deployment.apps "forgejo-forgejo" is invalid: spec.selector:
  Invalid value: {... "athanor.io/scrape-target":"pod" ...}: field is immutable`.

## 2. Live evidence that drove the design (2026-11-12, all read-only)

- `up{job="forgejo"}=0` with `count({__name__=~"forgejo_.*"})=38` (stale series),
  `probe_success{job="blackbox-forgejo"}=0` with `probe_duration_seconds=0.000102352`,
  `firing ForgejoDown 0` + `firing ForgejoProbeFailed 0`,
  while `EndpointSlice` was `ready:true/serving:true` and pod `Running 1/1`.
  Reading: app healthy, telemetry blind — the gap is data, not doctrine
  (skills `gateway-upstream-triage`, `observability-audit`, `observability-query`
  already covered procedure; nothing in skills/AGENTS.md/conventions was extended).
- Envoy cluster behind the stall:
  `envoy_cluster_name=kube-system/cilium-gateway-internal-gateway/forgejo_forgejo-forgejo-http_3000`.
- `rq_timeout` was already scraped (`scrape-envoy.yaml`) but had no alert and no panel;
  `rate[3m]` + `for: 5m` excludes the 10s class **by design** (sub-`for` events must land
  in 1m records + dashboard, never as pages).

## 3. Implementation, file by file (PR #410 unless noted)

1. `apps/forgejo/base/observability/scrape-service.yaml` — `scheme: https` → `http`,
   dropped `tlsConfig`. Reason: `:3000` serves plain HTTP (`PROTOCOL: http` in
   `apps/forgejo/base/helm-release.yaml`; TLS terminates at the Gateway). Live proof
   before the change: vmagent `lastError` was `http: server gave HTTP response to HTTPS client`.
   Bearer ref `forgejo-metrics/token` kept; its backing (`apps/forgejo/base/security/external-secret.yaml`
   + `contracts/contract.yaml`) exists, so the endpoint returns series (47 live).
2. `apps/forgejo/base/observability/probe.yaml` — `module: tcp_connect` → `http_2xx`.
   Reason: `tcp_connect` against a URL dies instantly (`too many colons in address`) and
   proves no content. Post-merge #413 also raised `scrapeTimeout: 5s` → `10s`
   (module timeout stays 5s) so a blocked target (5.0s) is distinguishable from healthy (ms).
3. `apps/forgejo/base/helm-release.yaml` (`deployment.labels`) — **the #410 version of this
   hunk was WRONG and is superseded**: adding `athanor.io/scrape-target: pod` there mutates
   `spec.selector.matchLabels` because chart 17.3.2 renders that map into Deployment metadata
   + selector + pod template (verified against tag `v17.3.2` template
   `upstream:templates/gitea/deployment.yaml`; the chart has NO pod-only label knob —
   `deployment.annotations` is metadata-only, `gitea.podAnnotations` is annotations-only).
   The #413 end state keeps this map byte-identical to live
   (`app.kubernetes.io/component: "server"` only) and enrolls the pod via
   `spec.postRenderers` kustomize strategic-merge patch targeting
   `Deployment/forgejo-forgejo`, `spec.template.metadata.labels` only
   (mold: `infrastructure/controllers/core/storage/longhorn/base/helm-release.yaml:26-45`, ADR-022).
4. `infrastructure/controllers/core/networking/cilium/base/observability/scrapes/scrape-envoy.yaml` —
   keep-list gains `cx_connect_timeout` + the `rq_time` histogram family
   (`bucket/count/sum`; ~21 series per cluster, bounded). Every series referenced by
   the new rules/panels must match this regex; `envoy_cluster_name` in `sum by (...)` is a
   label, not a series — exclude it from coverage checks.
5. `infrastructure/controllers/core/networking/cilium/base/observability/alerts-rules/envoy-upstream-rules.yaml` —
   2 alerts (`CiliumGatewayUpstreamRqTimeout`, `CiliumGatewayUpstreamConnectTimeout`,
   `for: 5m`, `severity: warning`) + 2 records (`envoy_gateway_upstream_*_1m`, window `[1m]`,
   filter `> 0`). Same window/`for` policy as the sibling arms by design.
6. `apps/observability/grafana/base/helm-release.yaml` — dashboard `gateway-envoy-upstream`:
   2 new panels whose `expr` equals the rule `expr` modulo whitespace (the comment says so;
   verify with whitespace-stripped comparison, not squeezed). 6 panels total + heartbeat.

## 4. Rejected alternatives (do not reopen without new evidence)

- CNP member-lane for forgejo in `blackbox-cnp`: fastest unblock, zero workload touch,
  but policy debt against the onboarding doctrine (`odd/tasks/cilium-policy-refining.md:40`).
  Fallback only.
- Forced recreate of the Deployment: unnecessary downtime; the postRenderers patch rolls normally.
- Reverting the label: removes the HR stall but returns the probe to fail-closed.
- `kubectl label pod`: drift, lost on next rollout.
- Retargeting the probe object: every k8s discovery role resolves to the forgejo pod IP after
  Service DNAT, so Cilium still enforces pod identity — no relabel-free path exists there.
- Extending skills/AGENTS.md/conventions: rejected, gap was data not doctrine; if the pattern
  repeats, promote via `agentic-learning-loop`, not inline.

## 5. Verification (all read-only; run in this order)

```bash
# HR healthy, no stall
kubectl get hr forgejo -n forgejo -o jsonpath='{range .status.conditions[*]}{.type}: {.status}/{.reason} {.message}{"\n"}{end}'
# Pod enrolled (expect a pod with athanor.io/scrape-target=pod)
kubectl get pods -n forgejo -l app.kubernetes.io/name=forgejo -o jsonpath='{range .items[*]}{.metadata.name}{" => "}{.metadata.labels.athanor\.io/scrape-target}{"\n"}{end}'
# vmagent targets (expect health up, empty errors)
kubectl port-forward -n victoriametrics svc/vmagent-vmagent 8429:8429 &  # then:
curl -s http://127.0.0.1:8429/api/v1/targets  # filter job=forgejo, job=blackbox-forgejo
# Metrics (port-forward svc/vmsingle-athanor-metrics-db 8428:8428, then instant queries):
#   up{job="forgejo"}                                              == 1
#   probe_success{job="blackbox-forgejo"}                          == 1
#   probe_duration_seconds{job="blackbox-forgejo"}                 ~ 0.004 (not ~5.0)
#   count({__name__=~"forgejo_.*"})                                > 0
#   count(envoy_cluster_upstream_cx_connect_timeout)               > 0
#   count(envoy_cluster_upstream_rq_time_bucket)                   > 0
# vmalert directly (NOT via vmsingle :8428/api/v1/rules, which is an unwired proxy path):
# port-forward the vmalert service :8080 on a FREE local port, then GET /api/v1/rules
# and confirm group cilium.envoy.upstream.rules holds both alerts + both records.
# Alertmanager GET /api/v2/alerts: expect no Timeout alertname firing when nothing stalls.
# avg_over_time(probe_success{job="blackbox-forgejo"}[5m]) rising 0->1 proves a fresh transition.
```

## 6. Measurement traps (each cost a real debugging round)

- `kubectl get <hr|kustomization>` `conditions[0].status` is NOT the Ready state
  (condition order is not guaranteed; layer-05 showed True there with `Ready: False`).
  Always filter `.status.conditions[?(@.type=="Ready")]`.
- `vmsingle:8428/api/v1/rules` returns zero groups — that path has no vmalert proxy;
  query vmalert directly.
- A local port-forward to an occupied local port (e.g. 8080 = SearXNG here) returns
  plausible-looking HTTP 200 from the WRONG service. Always use a free local port and
  check the forward log.
- Right after a rollout, `up{...}` may be briefly absent (discovery gap, not failure):
  re-measure after minutes and cross-check vmagent `/api/v1/targets`.
- `probe_duration_seconds` ≈ 5.0 with `probe_success=0` means blocked/dropped (policy or dead
  target); milliseconds mean healthy. After the 10s `scrapeTimeout`, only ~5.0s still
  reads as blocked.
- Empty record queries (`> 0` filter) with no stalls in the window are expected-healthy,
  not missing data. Same for empty AM results.

## 7. Current live state (2026-11-12, post-merge #413)

HR `forgejo` upgrade v21 `UpgradeSucceeded`, no Stalled; pod carries the label;
`probe_success=1` @ ~0.004s; `up{job="forgejo"}=1`; keep series flowing (27/120);
vmalert serves the Timeout group (re-started post-merge); AM quiet; Grafana HR v14 applied.
Open threads (NOT this lane): Gateway-hostname watcher + per-service SLO + status-page
vehicle (explicit T5 NEXT); visual dashboard check (needs a human Grafana session);
repo-wide 5s/5s probe-timeout equality outside this probe.
