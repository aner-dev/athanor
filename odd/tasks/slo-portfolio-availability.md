# ODD: feat/slo-portfolio-availability — SLO disponibilidad portfolio-site

**Objective:** SLO honesto y auditable para `portfolio-site` que sirva como señal hiring SRE: disponibilidad 99.5%/30d medida con blackbox `probe_success`, burn-rate alerts como código (Sloth → VMRule), dashboard Grafana y error-budget policy de 5 líneas + 1 postmortem.
**Branch:** `feat/slo-portfolio-availability`. Base: `forgejo/main` @ `6bf44e35` (PR #208). Principal queda en `main` intacto.
**Delivery:** single-PR (forecast ~290 líneas, bajo el budget ~400). Push + PR + merge = decisiones humanas.
**TDD:** off — no hay runner para IaC/manifests (sin pytest/pyproject; CI es `.forgejo/workflows/pr-gate.yaml`, solo gates). Checks: L1→L4 locales + `scripts/check-vmrules.sh` + `check-scrape-labels.sh`.
**Delegation:** T1 inline o worker único (1 superficie). T2–T4 delegan writer si tocan 2+ files no-triviales. Coordinador no edita antes de evidencia file:line de scouts.

## Specs

- **S1 (un solo SLO de producto primero).** Disponibilidad portfolio web: `probe_success{job="blackbox-global-http-2xx", instance=~".*portfolio.*"}` good/total, ventana 30d, objetivo **99.5%** (single-node hogareño creíble; 99.99% resta). Latencia p99 <1s es SLI-2, después.
- **S2 (no mezclar producto con plataforma).** Salud del clúster (`up`, kube-state-metrics, node-exporter) es SLO aparte posterior. El portfolio puede dar 200 aunque un `up` interno flapee y viceversa.
- **S3 (Sloth generator CLI, no operator).** `sloth generate` en GitOps produce `VMRule` versionado; el controller es aditivo (nunca borra huérfanos) y suma un segundo operator al pedo. Versión: Sloth `v0.16.0` + plugin `validate_victoria_metrics` + transformer a `VMRule`.
- **S4 (descubrimiento por label).** El `VMRule` generado lleva `athanor.io/rule: "true"` (exigido por `ruleSelector` en `.../victoriametrics/base/observability/alerts/alerts-engine-vmalert.yaml:16-19`, `selectAllByDefault: false`). Sin ese label vmalert lo ignora.
- **S5 (policy mínima auditable).** Ventana 30d multiwindow (`1h/6h` page, `6h/3d` ticket); budget <25% en 7d → freeze cambios no-críticos; >50% page critical / >10% ticket warning vía vmalertmanager→ntfy; precondición watchdog `VictoriaMetricsHeartbeat`; revisión mensual (3 meses holgado → endurecer a 99.9; quemas por single-node → sincerar objetivo).
- **S6 (nada inventado).** Todo número linkea a dashboard o a recording rules Sloth (`slo:sli_error:ratio_rate*`, `slo:error_budget:remaining`). Sin heartbeat válido, ningún SLO es válido.
- **OUT:** SLOs para cada exporter, RED del SWS estático (sin métricas de app), OpenSLO+Pyrra+operator todo junto.

## Tasks

- [x] **T1 — Etiquetar portfolio para blackbox + verificar serie.** CLOSED 2026-10-30 (worker report + parent re-apply: el cambio no estaba en ningún worktree, se aplicó inline en este branch). Superficie: `apps/portfolio-site/base/**` solo. (a) Leer `.../blackbox-exporter/base/observability/global-probe.yaml` + `.../victoriametrics/base/observability/probes/blackbox-discovery-probe.yaml`, confirmar selector (`athanor.io/probe: blackbox`). (b) Agregar label por el path soportado del chart app-template, nada más. (c) `kustomize build apps/portfolio-site/base | grep blackbox`; `scripts/check-vmrules.sh`, `check-scrape-labels.sh` si aplican. (d) Reportar query `probe_success{job="blackbox-global-http-2xx",instance=~".*portfolio.*"}` en VMSingle y lo observado. Checks: label presente en render; serie existe o gap escrito.
- [ ] **T2 — Spec Sloth YAML (1 SLO disponibilidad).** Spec 30d/99.5% + plugin VM validator primero en cadena (`overridePrevious: true`). Checks: `sloth generate` verde local; SLI coincide con labels reales del probe (relabeling verificado en VMSingle antes de cerrar).
- [ ] **T3 — Pipeline generate → VMRule + kustomize.** Transformer plugin (preferido) o post-proceso kind/apiVersion (`PrometheusRule`→`VMRule`, `operator.victoriametrics.com/v1beta1`) + patch label `athanor.io/rule`. Ubicación: `infrastructure/.../observability/rules/`. Checks: L2 render + L3 schema; `check-vmrules.sh` verde; Flux dry-run reconcilia.
- [ ] **T4 — Burn-rate alerts + routing + dashboard mínimo.** Alertas las genera Sloth (fast/slow); cablear a ruta `athanor-critical`/warning existente en `alerts-manager-ntfy.yaml`; dashboard Grafana con target line + burn. Checks: alerta test dispara; dashboard con datos reales; retención 3M/30d ok (`dedup.minScrapeInterval 30s`).
- [ ] **T5 — Policy doc + validación final.** `docs/conventions/slo-policy.md` (5 líneas S5) + runbook + validación gate completa. Checks: doc commiteado; gates verdes; 1 postmortem real o chaos con impacto del dashboard (o diferido explícito).

## Forecast

| Task | Est. líneas |
|---|---|
| T1 | ~10 |
| T2 | ~60 |
| T3 | ~80 |
| T4 | ~80 |
| T5 | ~60 |
| **Total** | **~290 single-PR** |

## Log

- **L1 (verbatim, pedido original):** "# ODD Research & Planning: SLOs en Homelab para Hiring DevOps/SRE/Platform K8s / ## Contexto Homelab K8s single-node, GitOps con FluxCD, observabilidad con OTel Collector + VictoriaMetrics + Grafana. Ya decidiste poner \"SLOs\" en la og-image y tu portfolio. El agente necesita evaluar si documentar/implementar SLOs tiene ROI real para conseguir entrevistas de DevOps/SRE/Platform K8s, o si es over-engineering para un homelab."
- **L2 — Research A (hiring):** sin causal "SLO=+X% entrevistas"; consenso guías SRE 2026: SLO/SLI/burn es vocabulario filtro ATS (SLO/SLI 93%, error budget 72%) y dashboard + postmortem es el artefacto de mayor valor. Orden ROI: dashboard con números > burn-rate como código > policy corta > postmortem > solo mención.
- **L3 — Viabilidad B (técnica):** Sloth v0.16 + transformer VMRule viable; vmalert compatible; encaje natural (VMRule + probe blackbox + vmalert ya están); esfuerzo 10–17h (~2–3 tardes), no 2–4h. Prerrequisito: serie `probe_success` existe (T1).
- **L4 — Worktree:** `feat/slo-portfolio-availability` creado desde `forgejo/main` @ `6bf44e35` vía `wt switch -c`; principal en `main` intacto. Este doc es el primer commit de la rama.
- **L5 — T1 closed 2026-10-30.** Worker reportó el cambio pero no persistió en ningún worktree (SLO y portfolio-site limpios al verificar). Parent lo aplicó inline: `service.app.labels: {athanor.io/probe: blackbox}` (precedente atuin). Validado: kustomize build muestra el label, `check-scrape-labels.sh` PASS, `check-vmrules.sh` PASS 0 NEW. Serie `probe_success{job="blackbox-global-http-2xx"}` a confirmar con cluster vivo.
