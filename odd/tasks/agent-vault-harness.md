# agent-vault-harness — router + anti-patrón pipe para que los agentes no se frenen en la vault

Objetivo: que un agente que toca OpenBao nunca se frene por (1) no cargar `vault-batch`/`bao-operator`, ni (2) pipear el unlock eval y matar el export en un subshell. Las skills ya existen — el hueco es el router que las carga y un anti-patrón sin documentar en el doc de ceremonias.
Parent track: odd/tasks/renovate-repair.md (Status: open; de ahí sale la evidencia del stall). Branch `fix/agent-vault-harness` desde `forgejo/main`.

## Specs

- **S1** Orden usuario verbatim: "crei que yahabia una agentic skill asi, pero si es un hueco, crealo y armalo."
- **S2** Orden usuario verbatim: "te autrorizo y ordeno a ese siguiente slice, ejecuta de punta a punta, crea PR y mergeá"
- **S3** Evidencia del stall (sesión renovate-repair, verbatim): `eval "$(mise run bao:auth)" 2>&1 | tail -5` → `AUTH_EXIT:0` pero `BAO_TOKEN` unset después; `mise run cluster:bao-session` → `BAO_TOKEN is unset — minting needs the OpenBao root token`. Causa: el pipe corre el eval en un subshell y el export muere con él.
- **S4** Doctrina existente que el agente no cargó: `.agents/skills/vault-batch/SKILL.md` (anti-patrón pipe medido 2026-11-28), `docs/conventions/host-credential-standard.md` §4 (el pop-up ES el pedido; never pipe), `docs/conventions/agent-privileged-ceremonies.md` §2 (one shell per ceremony, sin mención del pipe).
- **S5** Restricciones: docs-only (sin cambio de comportamiento); nunca MATERIAL; Conventional Commits + `-S -s`; base `forgejo/main` + base-integrity; PR contra forgejo con gates verdes; merge con token explícito S2.

## Tasks

- T1 (S3,S4) Router en `AGENTS.md`: toda tarea que toque OpenBao/BAO_TOKEN/gt:agent/gh:agent/converge carga primero `vault-batch` + `bao-operator`. Route: inline. Commit: work-unit 1 con T2.
- T2 (S3,S4) Anti-patrón pipe en `agent-privileged-ceremonies.md` §2: nunca pipe del unlock eval + verificación `[ -n "${BAO_TOKEN:-}" ]`. Route: inline. Commit: work-unit 1 con T1.
- T3 (S5) Validar: base-integrity + render/schema no afectados (docs-only) + `gt:agent` error actual ya es accionable (verificado en evidencia, sin cambio). Route: inline. Commit: n/a.
- T4 (S2,S5) PR + CI verde + merge vía `gt` con token S2. Route: inline. Commit: n/a (merge commit de Forgejo).

## Log

- L1 (2026-11-29, usuario verbatim): "crei que yahabia una agentic skill asi, pero si es un hueco, crealo y armalo."
- L2 (2026-11-29, usuario verbatim): "te autrorizo y ordeno a ese siguiente slice, ejecuta de punta a punta, crea PR y mergeá"
- L3 (evidence, 2026-11-29): stall medido en `fix/renovate-repair` — pipe del eval (S3); fix fue eval bare en la misma shell + `cluster:bao-session` (child 6h minteado, PR #1104 creado). Corrección honesta a S1: las skills existen; el hueco es router + anti-patrón.
