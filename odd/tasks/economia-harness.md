# ODD: economia-harness — agente-contador + document-management long-term

**Objective:** harness agéntico de economía personal para monotributo/Factura E (1/mes) + document management paperless-like pensado para LIFESPAN, no para este mes.
**Branch:** `feat/economia-harness` (worktree `homelab.feat-economia-harness`, base `forgejo/main`). Rama privada sin upstream.
**Delivery:** task doc es commit 1; luego 1 commit por unidad (skill, research doc, pilot report). TDD off (docs/skills/harness; verificación = dry-runs, builds, cero sends reales).
**Delegation mandate:** coordinator (parent) sintetiza; workers implementan en superficies disjuntas con handoff por referencia (`Spec: odd/tasks/economia-harness.md, Tn, Sn-Sm`, leer hasta `## Log`). Scouts/workers devuelven evidencia `path:line`, cero PII/montos reales en git (roles/plantillas en repo, valores en vault privado).

## Specs

- **S1:** "si, hagamoslo, asi creamos la skill de contador agente."
- **S2:** "investiga scouting para ver si hay skills parecidas. No debo ser el primero tratando de remplazar a un contador con agentes."
- **S3:** "Enriquece la research con eso, con como la IA modificó y esta modificando contaduría y economics jobs y ecosystem global-social-professional. Quiza no es tan raro lo que quiero hacer y es mas viable de lo que parece."
- **S4:** "TAmbien hace el deep-reserach de paperless-ngx y herramientas parecidas que sean super ROI en homelabbers para ahorrar burocracia y optimizarla de forma segura, quiza terminamos ejecutando el paperless-ngx deployment ahora."
- **S5:** "hay un paperless-ngx-ai, pero paperless-ngx en sí es python-written. quiza es un monstruo de CPU+RAM? QUiza hay un rust or go altenraitve mejro? reserach multi-scouting!"
- **S6:** "analiza deeply las altenraitvas a paperless-ngx, mencioasnte varias, pero la elegida es 1, y tengo que saber el rationale y tien que estar documetnado docs/.md"
- **S7:** "que estrategia para estudiar la creacion de factura y demas? tutorial en youtube de monotributo?"
- **S8:** "El objetvo no es hoy, o el mes que viene, es mi LIFESPAN long-term usage del homelab. Por eso siento relevante desplegar un paperless-ngx like project!"
- **S9:** "ok, abri ese worktree y ejecutalo con sub-agente."

## Tasks

- [ ] **T1 — Skill agente-contador.** Route: worker. Surfaces: `.agents/skills/economia-contador/**`. Specs: S1,S2,S3,S7. Skill LLM-first (180-450 tokens, frontmatter con trigger), boundaries: educativo, cita ARCA/BCRA con fecha, nunca interpreta ley ni reemplaza firma; cero PII en git.
- [ ] **T2 — Research doc document-management.** Route: worker. Surfaces: `docs/research/document-management-alternatives.md`. Specs: S4,S5,S6,S8. Tabla paperless-ngx vs papiro vs nexpaper vs godocs vs autofile vs toolkit-CLI actual; footprint CPU/RAM medido, deps, backup RustFS, API agente; elegida 1 + rationale; decisión deploy-ahora vs fase-2 long-term.
- [ ] **T3 — Estrategia estudio Factura E.** Route: worker (con T1). Surfaces: `docs/research/factura-e-study-strategy.md`. Specs: S7. Orden CUIT→punto venta E→MiPyME→prueba; criterios tutorial YouTube (2025+, exportación servicios, pantalla Facturador real, no vende app); links oficiales.
- [ ] **T4 — Pilot paperless-like.** Route: worker, solo vía `k3d-local-dev` lane, report-only primero. Surfaces: `odd/tasks/economia-harness.md` (reporte), sin tocar `apps/` ni `infrastructure/` live. Specs: S8. Pregunta evaluación + default no-enforcement; si hay deploy real va en slice aparte con autorización explícita.

## Log

- **L1 (verbatim 2026-11-16):** "si, hagamoslo, asi creamos la skill de contador agente. investiga scouting para ver si hay skills parecidas. TAmbien hace el deep-reserach de paperless-ngx y herramientas parecidas que sean super ROI en homelabbers para ahorrar burocracia y optimizarla de forma segura, quiza terminamos ejecutando el paperless-ngx deployment ahora. hay un paperless-ngx-ai, pero paperless-ngx en sí es python-written. quiza es un monstruo de CPU+RAM? QUiza hay un rust or go altenraitve mejro? reserach multi-scouting!"
- **L2:** scouts gentle-ai-explore x3 fallaron por rate_limit; fallback inline acotado (web_search paperless footprint + alternativas + AI accounting skills). Hallazgos: paperless 2GB mín/4GB cómodo idle 800MB-1.2GB; papiro/nexpaper/godocs/autofile como livianos; skills Receiptor-AI/openaccountant/cynco-labs/billpal confirman patrón intake→contador-firma.
- **L3:** worktree `feat/economia-harness` creado sobre `forgejo/main` (51baaae5) vía `wt switch --create`.
