# Mise runner seed hygiene (dedicated track)

## Objective
Extirpar la credencial del runner hardcodeada en `bao-seed-all` y dejar ceremonia explícita reproducible, sin tocar el resto del seed.

## Problem
`mise/tasks/cluster/bao-seed-all` siembra `RUNNER_UUID`/`RUNNER_TOKEN` estáticos en git con semántica seed-once (preserva si existe). El par válido solo puede nacer en Forgejo (UI `/admin/actions/runners`, API o `forgejo-cli`), así que generarlo en bootstrap rompe el pairing y devuelve el 403 visto en `Declare`. Además es credencial commiteada.

## Why
- Username/password del daemon según doc oficial de registration: cada registro crea un par único atado a la DB de Forgejo.
- El seed general debe seguir sembrando el resto; solo el bloque runner es la enfermedad (scope ya acotado en `odd/tasks/fix-openbao-transit.md:3`).

## Scope
- `mise/tasks/cluster/bao-seed-all` (quitar bloque runner ONLY, nada más)
- Ceremonia documentada (registro en Forgejo con nombre fijo `athanor-runner-0N`, full-set put en OpenBao, force-sync con annotate, restart del pod; higiene de trailing-newline; doctrina lengths-not-values)
- TIL de respaldo. NO ADR (fix operativo, no decisión arquitectónica nueva).

## Constraints
- No leer ni imprimir valores de secretos. Nombres y líneas solamente.
- Preservar todos los demás seeds. No tocar `mise.toml` salvo que el wiring lo exija (no lo exige).
- Prohibido `wt merge/remove` y `git worktree` fuera del lane asignado. [SUPERSEDED 2026-11-12: ver `AGENTS.md:61-63` — `wt switch -c --base forgejo/main` es plumbing del agente bajo sesión autorizada; `wt merge/remove` siguen prohibidos.] El humano provee el worktree por defecto, el agente trabaja adentro del que se le asignó.

## Delegation mandate
Coordinador sintetiza, scouts exploran. Coordinador escribe CERO ediciones antes de que los scouts devuelvan evidencia file:line (bloque seed, wiring, scope de fix-openbao-transit, ceremonia en secrets-ops-skills). Scouts devuelven evidencia solamente. Sin subagentes, ejecutar inline en orden y registrar el fallback.

## Actionable Checklist
- [ ] S1 quitar bloque runner de `bao-seed-all` (solo ese bloque, resto intacto)
- [ ] S2 documentar ceremonia explícita reproducible (nombre fijo, full-set put, force-sync, restart, higiene newline)
- [ ] S3 verificar: `rg` limpio en ese bloque, build del path runner, `scripts/check-adr.sh` PASS, TIL presente

## Authorized Scope
Usuario autorizó track dedicado para ejecutar en otro worktree en paralelo. Sin expansiones a otros secretos ni rediseño de OpenBao.

## Acceptance Criteria
- Cero literales de credencial runner en git.
- Ceremonia reproducible por un tercero sin adivinar valores.
- Diff repo solo seed-block + ceremonia/TIL.

## Applicable Checks
- `rg` del bloque sin valores.
- `kustomize build` del path runner.
- `scripts/check-adr.sh` PASS.
