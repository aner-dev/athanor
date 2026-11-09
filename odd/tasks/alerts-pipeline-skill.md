# alerts-pipeline skill + ntfy:topics helper + §6 errata

Header: curar lo aprendido del delivery del watcher (PR #340) en skill reutilizable + helper + errata. Skill único `alerts-pipeline` (ntfy como sección; no duplicar la convención de topics/auth).

## Specs

- S1 (verbatim, user): "¿Autorizás crear .agents/skills/alerts-pipeline y con qué alcance?" → "Skill + errata + helper".
- S2: skill cubre el loop produc→push→dashboard→regla→route→topic→phone + checklist; cita rutas exactas.
- S3: helper `ntfy:topics` = lista canónica + usos en repo; sin contacto server por defecto (listar topics del server es imposible: no hay API, el topic materializa al publicar).
- S4: errata §6 (host sin DNS cluster; ruta a ClusterIPs + resolve vía kubectl) fechada y medida; dashboard-parse check documentado (JSON opaco sin validador).

## Tasks

- [ ] U1 — Track + formatos (route: inline). Gate: CERO contenido hasta leer catalog + mise tasks.
- [ ] U2 — SKILL.md (route: inline, 1 archivo + registro en catalog si aplica).
- [ ] U3 — scripts/ntfy-topics.sh + stanza mise (route: inline; checks bash -n + shellcheck).
- [ ] U4 — Errata en llm-usage-tracking.md + dashboard check (route: inline, aditivo).
- [ ] U5 — Validar + commit + cierre (route: inline). Sin runner (docs/skill); TDD off.

## Log

- L1 (request verbatim): "usa este contexto y todo lo que hicimos como argumento y contexto curado para analizar alerts pipeline en si. debemos mejorar el harness? creaste un ntfy topic? o no? podemos hacer un 'ntfy ls topics' kind of command? esta eso en una .agents/skills/ntfy? debe existir tal skill! y/o una .agents/skills/alerts-pipeline! seguiste el estandar? debemos extednerlo?"
- L2 (análisis 2026-11-09): ningún topic creado (correcto: 1 por consumer class, nunca por alerta); ningún skill ntfy/alerts existe; `ntfy ls` literal imposible (sin API); estándar seguido con desvíos menores declarados (~/bin vs scripts/+mise; dashboard sin validador; sign-off).
- L3: TDD off (skill/docs/helper shell sin runner; checks: bash -n + shellcheck + frontmatter parse). Delivery single commit (<400 líneas), ask-on-risk. Risk: none (docs + helper read-only por defecto).

## Estado

- Progreso: U1 en curso.
- Next: U2 → U3 → U4 → U5.
- L4 (U5 2026-11-09): helper verificado vivo (`mise run ntfy:topics` lista 4 topics + routing + usages). Skill 100 líneas, frontmatter OK. Commit único con las 5 piezas.
