# feat/cilium-envoy-observability — the envoy_* series nobody collects

Status: Active. Date: 2026-11-11.
Branch `feat/cilium-envoy-observability` from `forgejo/main` `35ff18f0`. Delivery: `ask-on-risk`
(forecast ~120 authored lines, manifests + docs, single PR).
Test runner: `scripts/validate-kustomize.sh` (L2) + `scripts/validate-kubeconform.sh` (L3) scoped to
`infrastructure/controllers/core/networking/cilium`; TDD disabled (no code, declarative manifests).
Lane: disposable-full (the diff includes a CNP edit, so the lane is the network one; local proof is
render + schema, and k3d CNP validation is available if the CNP form is contested).

## Specs

- **S1** (user, verbatim, 2026-11-11) "Quiza debemos expandir la obsrebvabilidad de cilium usando
  cilium-dbg envoy admin metrics + alerts pipeline o algo asi?" — the Envoy upstream counters must
  become collected metrics with an alert path, not a CLI-only debugging surface.
- **S2** (measured, 2026-11-11) `svc/cilium-envoy` exists in `kube-system` (selector
  `k8s-app: cilium-envoy`, `envoy-metrics:9964→9964`); the DaemonSet container declares
  `envoy-metrics:9964` and `envoy-admin:9901`. Cilium scrapes today are agent (`VMPodScrape`),
  operator, hubble, hubble-relay — **there is no scrape for cilium-envoy**.
- **S3** (measured, 2026-11-11) `count(envoy_cluster_upstream_cx_total)` = **0 series** in
  VictoriaMetrics, with a positive control `count(cilium_agent_api_process_time_seconds_count)` =
  **8 series** on the same endpoint. Consequence: `alerts-rules/cilium-rules.yaml` L83-L85 reference
  `envoy_http_downstream_rq_xx`, and the 2026-11-02 TIL documents alerting on
  `envoy_cluster_upstream_cx_connect_fail` — **those rules cannot fire**.
- **S4** (user, verbatim, 2026-11-11) "Sí, arrancá el lane ahora en paralelo" — plus the stated
  caution: turning the scrape on wakes the dormant `envoy_*` rules, so the alert thresholds must be
  deliberate rather than whatever compiles.

## Tasks

- T1 [x] S1–S4 — Feature doc como commit #1. Route: inline.
- T2 [x] S2 — `VMServiceScrape` de `cilium-envoy` (`k8s-app: cilium-envoy`, puerto `envoy-metrics`, path `/metrics`) + entrada en el kustomization. Route: inline (un archivo + una línea).
- T3 [x] S2 — CNP: permitir vmagent → `9964` en `production/network-policies/ccnp-infra-observability-baseline.yaml`, que ya documenta puertos excluidos y por qué. Route: inline.
- T4 [x] S1,S3,S4 — VMRule de los tres contadores upstream con ventana sostenida (sin flappear en el asentamiento EDS de ~60 s), ruteada a ntfy `athanor-system`. Route: delegated writer (archivo de reglas nuevo + elección razonada de umbrales).
- T5 [x] S3 — Documentar lo que costó la ausencia: el README de observability declara el scrape, la alerta y la lección de las series vacías. Route: delegated writer (misma unidad que T4).
- T6 [x] S1 — Gates (`validate-kustomize`, `validate-kubeconform`, `check-base-integrity`) + PR vía `gt`. Route: inline.

## Log

- L1 (user, verbatim, 2026-11-11): "Quiza debemos expandir la obsrebvabilidad de cilium usando
  cilium-dbg envoy admin metrics + alerts pipeline o algo asi?"
- L2 (user, verbatim, 2026-11-11): "Sí, arrancá el lane ahora en paralelo".
- L3 (measurement, 2026-11-11): the scrape gap was proven, not inferred — `svc/cilium-envoy` exists
  with `envoy-metrics:9964`, no `VMServiceScrape` selects it, and VictoriaMetrics returns 0 series for
  `envoy_cluster_upstream_cx_total` against a positive control of 8 series. Triggering incident: a
  ~1 min 503 on forgejo where Envoy reported `upstream_cx_none_healthy=12` and nobody was alerted
  (`docs/research/gateway-envoy-postmortem.md` §2026-11-11).
- L5 (handoff, T1): `odd/cilium-envoy-observability/handoff/t1-feature-doc.md` — el doc de feature como commit #1, con S1-S4 citando al dueño y las mediciones que prueban el hueco.
- L4 (decision, 2026-11-11): alert thresholds must be deliberate, not compiled-in defaults. A
  `none_healthy` burst exists in the documented post-restart EDS settling window (~60 s), so the rule
  requires a sustained window before paging `athanor-system`; the spike stays visible in the metric
  without waking a human every rollout.
- L6 (handoff, T2): `odd/cilium-envoy-observability/handoff/t2-t3-scrape-cnp.md` — `VMServiceScrape` `k8s-app: cilium-envoy` / `envoy-metrics` / `/metrics` con keep-list de familias (no las ~700 series), registrada en el kustomization. L2 `PASS 110 | FAIL 0`, L3 `Invalid: 0, Errors: 0`.
- L7 (handoff, T3): `odd/cilium-envoy-observability/handoff/t2-t3-scrape-cnp.md` — `port: "9964"` agregado al lane 3b del CCNP (`toEntities: host, remote-node`, junto a 9962/9963/9965): un puerto más en un allowlist existente, sin peer class nuevo ni label de namespace.
- L8 (handoff, T4): `odd/cilium-envoy-observability/handoff/t4-t5-vmrule.md` — 4 alertas con política de ventana (3m rate vs 5m `for`, para no paginar en el asentamiento EDS de ~60 s), ruteo matched a `athanor-system` por `alertgroup: networking` + `severity: warning` (critical lo desviaría a `athanor-critical` por la ruta 1).
- L9 (handoff, T5): `odd/cilium-envoy-observability/handoff/t4-t5-vmrule.md` — README con el mapa de scrapes y la lección "una query `envoy_*` vacía es defecto de colección, no salud".
- L10 (decision, 2026-11-11): cierre del hallazgo del writer sobre `expected-targets.yaml`. `cilium-envoy` agregado con `required: true` (52 jobs requeridos, era 51) + entrada en `unknown-allowlist.yaml` con la verificación viva del binding + `CiliumEnvoyScrapeDown` como cuarta regla. Sin eso, un scrape roto vuelve a ser silencioso: el mismo defecto que este feature existe para arreglar.
- L11 (checks, 2026-11-11): `check-vmrules` 125 reglas / 0 NEW · `check-scrape-labels` PASS · L2 `PASS 110 | FAIL 0` · L3 `1433 recursos, Valid 1233, Invalid 0, Errors 0` (antes de registrar el archivo era 1425/1225, prueba de que ahora sí entra al bundle).
- L12 (handoff, T6): `odd/cilium-envoy-observability/handoff/t6-gates-pr.md` — PR #381 mergeado (`27c68db8`); pre-merge L2 110 PASS / L3 1233 valid, `check-vmrules` 52 jobs requeridos / 0 NEW. Aceptación post-merge medida: objetos en 15 s, `count(envoy_cluster_upstream_cx_total)` 0 → 25 series, `up{job="cilium-envoy"}` = 1, vmalert con 4 reglas `health: ok` / `state: inactive` cada 30 s, y el grupo dormido `cilium.envoy.rules` ahora evaluando.
- L13 (closure, 2026-11-11): ninguna alerta disparó todavía — con cero fallas sostenidas desde el merge, los umbrales `> 0.005` siguen calibrados por razonamiento. La primera eyección real es el dato que falta, y decirlo es parte del cierre: no se declara "alerting probado" por tener las reglas cargadas.
