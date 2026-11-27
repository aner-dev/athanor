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

- [x] **T1 — Skill agente-contador.** DONE 2026-11-16 worker A. `.agents/skills/economia-contador/SKILL.md` (57 líneas, frontmatter válido, cero PII). Specs: S1,S2,S3,S7.
- [x] **T2 — Research doc document-management.** DONE 2026-11-16 worker B. `docs/research/document-management-alternatives.md` (163 líneas, elegida 1 = toolkit-CLI + carpeta, papiro piloto fase-2, paperless-ngx descartada ahora). Specs: S4,S5,S6,S8.
- [x] **T3 — Estrategia estudio Factura E.** DONE 2026-11-16 worker A. `docs/research/factura-e-study-strategy.md` (126 líneas, orden CUIT→PV E→MiPyME→prueba, filtro tutorial sin video afirmado). Specs: S7.
- [x] **T4 — Pilot paperless-like.** DONE report-only 2026-11-16 worker B (§6 del doc T2, pregunta falsable + gates G0-G4, default no-enforcement, cero PII, sin tocar `apps/` ni `infrastructure/`). Specs: S8.
- [ ] **T5 — Auditoría de merge-blockers.** 2026-11-17 worker C, todo offline (sin cluster, sin credenciales). Gates mecánicos verdes, **la rama todavía no está lista para PR**: quedan 3 blockers abiertos.

  | # | Blocker | Evidencia observada | Estado |
  |---|---|---|---|
  | B1 | el guard del vault no cubre un path que todavía no existe dentro de un repo | `scripts/document-vault-init.sh:27` corre `git -C "$VAULT" rev-parse`; sobre un path inexistente devuelve `fatal: cannot change to …` exit 128 y el chequeo se saltea → vault nuevo bajo un repo cuyo `.gitignore` ignora sólo `docs/` creó `facturas/` + `index.csv` adentro con exit 0 | [ ] abierto — el fix vive en `scripts/`, fuera de la superficie de este worker |
  | B2 | 36 commits detrás de `forgejo/main` (a8e9e9517) | `scripts/check-base-integrity.sh --base forgejo/main --all` → ancestry PASS (fork 51baaae59), tree-drift PASS (0 borrados), SIGNAL stale: 4 adelante / 36 atrás, **sin overlap de archivos** | [ ] abierto — rebase antes de que el PR aterrice (coordinator) |
  | B3 | árbol de trabajo sucio: 5 archivos modificados + 2 de esta unidad | `git status --short` | [ ] abierto — slices pendientes (parent) |

  Cerrados en esta auditoría:

  - [x] Base-integrity gates (ancestry + tree-drift) → exit 0.
  - [x] ADR lifecycle + governance + colisión de NNN contra la base → `scripts/check-adr.sh --base forgejo/main` exit 0, 7/7 checks, 126 archivos, 124 filas de INDEX.
  - [x] Las 3 filas de research del feature están en el índice (`docs/research/INDEX.md:46-48`).
  - [ ] ADR-128 sigue `Proposed`: lo acepta el review humano, no es blocker mecánico.

  Specs: derivado de L4 (pedido de "crear el PR"), sin S propio.
- [x] **T6 — Integración skill ↔ script.** DONE 2026-11-17 worker C, **borrador sin commitear** (commitea el coordinator). `.agents/skills/economia-contador/SKILL.md` §References: subsección "Vault privado (ADR-128)" con ejemplo de uso de `scripts/document-vault-init.sh`, convención `<vault>/facturas/AAAA-MM/` + `facturas/index.csv` (header `fecha,tipo,origen,archivo,sha256,notas`), qué plano guarda cada cosa (vault/repo/backup) y el guard de git-ignore **con su límite medido**. `Hard Rules` y `Decision Gates` sin tocar. Verificación offline en `/tmp` (ver L4). Specs: S1,S7.

## Log

- **L1 (verbatim 2026-11-16):** "si, hagamoslo, asi creamos la skill de contador agente. investiga scouting para ver si hay skills parecidas. TAmbien hace el deep-reserach de paperless-ngx y herramientas parecidas que sean super ROI en homelabbers para ahorrar burocracia y optimizarla de forma segura, quiza terminamos ejecutando el paperless-ngx deployment ahora. hay un paperless-ngx-ai, pero paperless-ngx en sí es python-written. quiza es un monstruo de CPU+RAM? QUiza hay un rust or go altenraitve mejro? reserach multi-scouting!"
- **L2:** scouts gentle-ai-explore x3 fallaron por rate_limit; fallback inline acotado (web_search paperless footprint + alternativas + AI accounting skills). Hallazgos: paperless 2GB mín/4GB cómodo idle 800MB-1.2GB; papiro/nexpaper/godocs/autofile como livianos; skills Receiptor-AI/openaccountant/cynco-labs/billpal confirman patrón intake→contador-firma.
- **L3:** worktree `feat/economia-harness` creado sobre `forgejo/main` (51baaae5) vía `wt switch --create`.
- **L4 (verbatim 2026-11-17):** "pero, no deberiamos mejorar su integracion de alguna manera? testeá y enriquecelo al maximo hasta crear el PR". Worker C, superficies `.agents/skills/economia-contador/SKILL.md` + este doc. Qué se hizo: (a) T6 — wiring skill→script en §References (uso, convención de carpetas + `index.csv`, nota de git-ignore con el límite medido del guard), sin tocar Hard Rules ni Decision Gates; (b) T5 — auditoría offline de merge-blockers con `check-base-integrity` (PASS, 36 atrás) y `check-adr --base forgejo/main` (PASS 7/7); (c) test offline del vault-init en `mktemp -d`: header byte-exacto `fecha,tipo,origen,archivo,sha256,notas\n`, `facturas/AAAA-MM/` creada, re-run idempotente (exit 0, 1 línea de CSV), rechazo exit 2 con `refusing: … facturas/ is NOT ignored` cuando el path existe en un repo sin ignore, aceptación con exit 0 cuando sí está ignorado, exit 2 en `.git` y en invocación sin argumentos. Hallazgo B1: el guard no dispara sobre un path inexistente (exit 128 en `git -C`), así que un vault nuevo dentro de un repo se crea sin aviso — documentado como límite, fix pendiente en `scripts/`. Cero PII, cero montos, sin cluster ni credenciales, nada commiteado.
