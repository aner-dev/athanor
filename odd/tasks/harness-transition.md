# Harness transition — fase 1→2, lanes, gates y sesión systemd

Status: Active. Date: 2026-10-28.
Branch `refine/harness-transition` (from verified `forgejo/main` @728aad89, private, no upstream). Delivery: single-PR. Test runner: n/a (docs/config/scripts only); mechanical checks below.
Lane: none (harness docs/scripts, no manifests).

## Problem

El workflow fase-1-read-only → fase-2-worktree existe en la cabeza del operador pero no como gate mecánico: quién crea el worktree contradice AGENTS.md vs S3, el `lane:` no es campo exigido, `worktrunk-tea-flow` empieza tarde (sin fila "análisis listo"), y el modelo de aislamiento k3d (Flux reconcilia la branch, nunca prod) vive en un log, no en regla.

## Specs

- **S1** Resolver contradicción worktree human-only (AGENTS.md) vs agent-creates (S3 de `agentic-harness-standard.md`): AGENTS.md reescrito, precedencia declarada. Check: `rg -n "human creates every feature worktree|may create the feature worktree" AGENTS.md` coherente con el flujo S3.
- **S2** `lane:` + slug como campo exigido del plan: `odd-plan-standard.md` declara `lane:` (values/docs→L2-L3 local, app→instant, CNP/red/Flux→disposable-full, live solo post-merge, none cuando no hay manifests); `check-odd-plan.sh` falla en planes Active sin `lane:` válido o slug fuera de `branch-worktree-naming.md` (13 prefijos, scoped: solo planes cambiados vs base).
- **S3** Fila de transición en `worktrunk-tea-flow`: análisis listo → valida slug → `wt switch --create <type>/<slug> --base forgejo/main` → plan como commit #1 → registra `lane:`. Sin duplicar `k3d-local-dev` (link, no copia).
- **S4** Bloque isolation model en `k3d-local-dev`: prod Flux reconcilia `main` only y nunca ve branch; cada cluster efímero corre su propio Flux que reconcilia el slice branch en kubeconfig dedicada que aborta cuando falta. Check: `flux diff` no ve branch (documentado), `validate` re-deriva kubeconfig del slug.
- **S5** Sesión systemd estandarizada (post-Arch/Omarchy, Xorg): `docs/k3d/session-start.sh` (usuario; sudo solo adentro para `systemctl start podman-rootful-k3d`) + `session-stop.sh` (lista vacía → stop → verifica 0). Nunca enable-at-boot, nunca TCP. ADR-099 sigue Proposed hasta un loop verde. Check: `bash -n` + `shellcheck -S warning` en ambos.
- **S6** TILs: `2026-10-28-ci-cluster-decoupling.md` (CI nunca toca clusters, sin cambios runner/core) y `harness-no-at-loading-rationale` (trigger por estado, `@` solo override). Check: existen en `docs/til/` y sus Engram ids citados en `## Log`.

## Tasks

- [ ] T1 S1 — Reescribir bloque worktree de AGENTS.md (precedencia + quién crea qué). Route: inline (1 file, no mapping trigger). Commit: 55ddb10b.
- [ ] T2 S2 — `lane:` en `odd-plan-standard.md` + regla en `check-odd-plan.sh` (scoped). Route: inline (shape + check + template, un behavior). Commit: this slice.
- [ ] T3 S3 — Fila transición en `worktrunk-tea-flow`. Route: inline (1 skill file). Commit: 9c94ba08.
- [ ] T4 S4 — Bloque isolation model en `k3d-local-dev`. Route: inline (1 skill file). Commit: f899d8d3.
- [ ] T5 S5+S6 — `docs/k3d/session-start|stop.sh` + 2 TILs. Route: inline (scripts nuevos + docs). Commit: this slice.

## Forecast

~120 authored lines (docs + 2 scripts shell). Estrategia: single-PR (`ask-on-risk` default, bajo forecast).

## Checks

- `bash -n` + `shellcheck -S warning` en scripts tocados/nuevos.
- `scripts/check-base-integrity.sh --base forgejo/main --all`.
- `check-odd-plan.sh` sobre este plan (debe pasar: Active + lane + slug válidos).
- `wt hook pre-merge --dry-run` (on-demand, CI es el gate que bloquea).
- Nunca: sudo por el agente, runtime patches, cluster lifecycles en CI, commits a `main`.

## Delegation

- Todo inline en esta sesión (cada tarea ≤2 files colindantes, un behavior; ningún trigger de writer dispara).
- Coordinator no delega scouts: el mapa ya existe en esta sesión (MUSE.md).

## Log

- L1 (owner, verbatim, 2026-10-28): "implemente un estandar de development basado en K3D, junto a un obvio improvement & integration del harness. PERO, creo que aun esta suboptimo y necesita otro worktree de refining y terminar de implementarlo."
- L2 (owner, verbatim, 2026-10-28): "si, ejecutá de punta a punta"
- L3 (evidence, 2026-10-28): worktree creado por el agente con `wt switch --create refine/harness-transition --base forgejo/main --no-cd` (autorizado en sesión, rama privada sin upstream); HEAD `728aad89` = `forgejo/main`.
- L4 (Engram mirrors): `harness-no-at-loading` id 1218; `ci-cluster-decoupling` id 1220; `odd/harness-transition/tasks` id 1221.
- L5 (evidence, 2026-10-28): T2 done 48047984 — `Lane:` exigido en planes Active (vocabulario cerrado, regla 7 de `check-odd-plan.sh` + línea en `odd/TEMPLATE.md`); este plan autocumple con `Lane: none` en línea propia; probes negativas verdes (sin `Lane:` e inválida fallan).
- L6 (evidence, 2026-10-28): T3 done 9c94ba08, T4 done f899d8d3. T5 files: `docs/k3d/session-start|stop.sh` (`bash -n` + `shellcheck -S warning` clean, `chmod +x`), TILs `2026-10-28-ci-cluster-decoupling.md` + `2026-10-28-harness-no-at-loading-rationale.md`. Slice note: el aviso post-commit cuenta vs `origin/main` (mirror codeberg, ~1100 commits atrás); slice real vs `forgejo/main` = 5 commits, ~150 líneas, single-PR per forecast.
- L7 (evidence, 2026-10-28): pushed `refine/harness-transition` to `forgejo` (now shared: merge-only, never rewrite); PR forgejo_admin/athanor#187 (`type:refactor`, ready, CI en UI del humano).
