# ODD: observability-audit skill (+ query adapter)

**Branch:** `feat/observability-audit-skill` (from main).
**Route:** skill authoring (house `skill-creator` + `skill-registry` process).
**Status:** scaffold committed; execution happens in a FRESH session in this
worktree (`wt switch feat/observability-audit-skill`).

## Objective

Two house skills so every workload answers the same observability questions:
(1) `observability-audit` — pre-incident completeness per pillar
(emit → collect → parse → alert → dashboard, with explicit N/A reasoning);
(2) `observability-query` — query VL/MetricsQL/traces/Alertmanager in repo
dialect (curl-based; MCP is 0-active here). Triage skill untouched;
vmanomaly out; upstream patterns vendored with attribution, never reinvented.

## Specs

- S1 (user verbatim): "no deberiamos encapsular este 'observability-audit'
  dentro de una SKILL.md para cargar frente a cualquier workload? ya que haré
  las mismas preguntas en muchisimos mas workloads ademas de headscale."
- S2 (user verbatim): "hace un explore thorough del repo, y tambien fetchea
  internet sobre agentic skills de OTel collector,
  victorialogs-traces-metrics, inclusive grafana, y demas."
- S3 (user verbatim): "creo que acabamos encontrar un 'agentic observability
  functional gap' que merece su propio y thorough worktree!"
- S4: `observability-audit` = pre-incident completeness; `observability`
  (existing) = post-incident triage. Names encode the phase; no overlap.
- S5: query adapter follows upstream `VictoriaMetrics/skills` query-plugin
  shape (curl + `VM_*_URL` + curl-config-file auth, mode-0600 — compatible
  with house no-secret-values hygiene), with house endpoints/CNP lanes.
- S6: skill-registry updated when skills land (house protocol).

## Tasks

- [x] T1 — Inventory live query endpoints + auth + CNP-safe paths
  (vmsingle/VL/VT/Alertmanager/Grafana). No fiction: every endpoint proven
  by effect before the skill names it. (S2)
- [x] T2 — Author `observability-audit/SKILL.md` (trigger, per-pillar
  checklist, N/A reasoning, output contract, triage boundary). (S1, S4)
- [x] T3 — Author `observability-query/SKILL.md` + references (adapted VM
  query pattern, house endpoints). (S5)
- [x] T4 — Self-test both skills against headscale (the workload that
  birthed the checklist: scrape ✓, no rules, no dashboard, traces N/A).
- [x] T5 — skill-registry update + review pass. (S6)

## Log

- L1 — User verbatim (2026-11-06): "esto me suena MUY AGNOSTICO Y GENERAL.
  es decir, no deberiamos encapsular este 'observability-audit' dentro de
  una SKILL.md para cargar frente a cualquier workload? ya que haré las
  mismas preguntas en muchisimos mas workloasd ademas de headscale. hace un
  explore thorough del repo, y tambien fetchea internet sobre agentic skills
  de OTel collector, victorialogs-traces-metrics, inclusive grafana, y demas.
  creo que acabamos encontrar un 'agentic observability functional gap' que
  merece su propio y thorough worktree!" + "crea el worktree y commiteá, yo
  ejecuto en sesion fresca".
- L2 — Prior evidence: repo inventory (apps/observability: grafana, ntfy,
  otel-collector, victorialogs, victoriatraces; triage skill read-only hops);
  web (VM skills suite + MCPs, Grafana MCP, OTel skills dash0/ollygarden/
  henrikrexed/Honeycomb); MCP env 0-active → curl-based. Engram #1478.
- L3 — T1 manifest inventory (2026-11-07, explorer timed out provider_unavailable → fallback inline, manifest-level only, live-effect proof PENDING): metrics VMSingle athanor-metrics-db/ns victoriametrics, svc vmsingle-athanor-metrics-db:8428 (alias→container 8429), route vmui.athanor.local, VMUser grafana-reader (grafana ns, tokenRef grafana-metrics/token, paths /api/v1/query*, /label/*, /metadata), CNP cnp-victoriametrics-pipeline (grafana→8428/8429/8880, ingress→8428/8429, otel→8428) + grafana-cnp egress to victoriametrics:8428/8429; logs VL svc victorialogs-victorialogs-victoria-logs-single-server.victorialogs:9428 (grafana datasource + otel otlphttp/victorialogs …/insert/opentelemetry/v1/logs, CNP 9428); traces VT svc victoriatraces.victoriatraces:10428 (/select/jaeger + /select/tempo in grafana, otel otlphttp/victoriatraces …/insert/opentelemetry/v1/traces, CNP 10428); alerts VMAlert central-vmalert + VMAlertmanager vmalertmanager:9093 + VMAlertmanagerConfig ntfy-channel-routing (ntfy-webhook-auth refs, ntfy:8080 lane); collector vmagent-vmagent:8429 route vmagent.athanor.local + otel svc otel-collector-agents 4317/4318; headscale T4 baseline: VMServiceScrape headscale-scrape (headscale-system, port metrics :9090 /metrics) ✓, VMRule NONE in apps/headscale (rg NONE-FOUND), dashboard NONE. Draft scaffolds 38 lines each. Ficción-flag: FQDNs/ports from manifests + Grafana/OTel cross-refs (convergent), NOT live-proven (no k8s query this session); skill must not name live URLs until T4 effect-check (curl via gateway/CNP lane) passes.
- L4 — T4 self-test headscale BY EFFECT (2026-11-07, live cluster, read-only port-forwards; post cold-boot state, node reboot ~165m prior, 44 restarts on pipeline pods): metrics EMIT ok (svc endpoints live 10.42.189.130:9090) but COLLECT BROKEN — vmagent `serviceScrape/headscale-system/headscale-scrape/0` DOWN, `up{job="headscale"}`=0 both series, lastError `no route to host` → handoff `observability` triage (S4 boundary held); parse UNKNOWN behind collect; alert GAP (no VMRule in apps/headscale/, cluster-wide VMRule list confirms none for headscale); dashboard GAP (file-seeded dashboards only vm-seed-overview/llm-usage/slo-portfolio-site). Logs EMIT ok (`kubectl logs` streams) but COLLECT BROKEN — VL `stats * _time:1h`=0 rows, headscale 24h empty → triage handoff. Traces N/A confirmed (VT `/api/services`=[] + no instrumentation point, na-catalog entry stands). Infra findings (out of scope, handed to triage, not repaired here): `VictoriaTracesDown` FIRING (victoriatraces-0 unresponsive per vmalert, yet pod Running + Jaeger API 200 — probe-vs-API split), `vm-backup` pod CreateContainerConfigError 97d. Endpoints.md: all four backends promoted manifest-only→proven-live 2026-11-07 (endpoints ANSWER; data-absence is pipeline state, not endpoint fiction).
- L5 — T5 done 2026-11-07: registry verified current (rows 71-72, no edit needed), secret scan clean, S1-S6 all covered; work-unit commit 9901b9ed (signed) holds T1-T5. No push/PR — human decision per repo policy.
- L6 — Review fixes 2026-11-07 (review 9901b9ed+005a7730): `curl -q` en 6 calls (api-reference + SKILL paso 2 + endpoints T4), warning `start`/`_time` VL, unidades traza + no re-agregar `/select/jaeger`, Tempo marcado house-only, cross-API como house rule con 2 excepciones (atribución corrige misattribution + snapshot/nota modified), leyenda `proven-live`=endpoint responde (0 filas/`[]` no es ficción), VL doblado confirmado live (`kubectl get svc -n victorialogs` + grafana values:143-147; OTel simple declarado DIVERGENCIA a triage), vmalertmanager nombre completo (`alerts-engine-vmalert.yaml:58`). Checks: secret scan limpio, frontmatter válido, base-integrity PASS (36 behind sin overlap).
- L7 — Fix-round cierre (review PR #320, merge-only, SIN rewrite: rama compartida con escritor activo, update-strategy regla 4): scaffold d34c3ea1 queda sin Signed-off-by (desviación aceptada y registrada; attestation del PR corregida en el body); boxes T1–T5 tickeados; registry aclarado (`.agents/skills/catalog.yaml` = Catalog Flux upstream, 13 líneas, sin índice house que editar — corrige «rows 71-72» de L5); rama sincronizada con main vía merge 58bcf383 (merge-base 970a668c); scope del PR intacto (7 archivos) + este commit.
