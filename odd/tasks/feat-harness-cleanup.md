# ODD: feat/harness-cleanup — audit script + hook fail-soft + skill hygiene for worktree cleanup

**Objective:** Convertir la doctrina worktree-cleanup probada en la sesión (verificar vs `forgejo/main`, rescatar docs únicos, ramas-archivo) en harness: script de auditoría, hook fail-soft, fix del test gt, edits de skills y convención nueva.

**Branch `feat/harness-cleanup`** — worktree `~/workspaces/homelab.feat-harness-cleanup`, base `forgejo/main@058c38e7`. **Route:** direct-inline (exploración ya hecha en la sesión previa; sin workers en este runtime). **TDD:** off (precedente del repo: verificación por efecto + suites offline); excepción T4 con RED/GREEN observado. **Delivery:** ask-on-risk (forecast ~450 líneas; un solo PR cohesivo salvo que el conteo lo rompa).

Status: Active. Date: 2026-11-02.
Lane: none (cero manifests; verificación = suites bash offline + shellcheck + scripts/check-odd-plan.sh).

## Specs

- **S1 (scope autorizado, verbatim).** Usuario: "ejecutemos todo, es una gran idea." Sobre la propuesta: "mejoras en el harness, constraints, cleanup SKILL.md, etc". Alcance = A (5 constraints) + B (audit script, hook fail-soft, prune, test fix, manifest) + C (skill edits, convención nueva) + D (verificar mirror Engram). Check: cada ítem con su commit abajo; nada fuera de la propuesta sin orden nueva.
- **S2 (worktree propio + PR, verbatim).** "Pero requiere su propio worktree. Asi que ejecuta hasta llegar a PR siguiendo estandares ('wts -c feat/<name>', etc etc)". Check: rama `feat/harness-cleanup` (<30 chars, prefijo cerrado), base `forgejo/main`, doc como commit #1, push a `forgejo`, PR con template + label `type:feature`, merge solo con orden humana.
- **S3 (ground truth, probado).** `forgejo/main` + `git ls-remote` mandan; main local divergió ±2K y el tracking mintió (1601/1600); el "ancestor of main" de `wt` usa el main local. Check: el audit script compara contra `forgejo/main` y documenta la trampa en la convención.
- **S4 (puerta destructiva, probado).** El paso destructivo es `git branch -D`, no `wt remove` (wt conserva no-mergeadas). Check: el script solo diagnostica (exit 0/1/2, nunca borra); la convención exige prueba de contenido antes del -D.
- **S5 ( dirt triage + archivo, probado).** Regenerable (`mise.lock` churn) vs único (docs ODD untracked, edits workdir); rescate = commit en rama + rama-archivo (precedentes `2a5a4f86`, L20/L21). Check: convención con el procedimiento + 3 ramas-archivo citadas como ejemplo.
- **S6 (remotos stale, probado).** `merge-base --is-ancestor remoto rama` antes de `push --delete`. Check: regla en la convención + el script reporta contenencia cuando hay remoto.
- **S7 (pegado, probado).** Los chains largos se parten en zsh (`git -C` perdió su arg 2 veces). Check: `shell-paste-harness` suma tope de longitud, `cd` antes que `git -C`, cierre verify-after.

## Tasks

- [x] T1 — Feature doc + mirror Engram (este commit). Route: inline. Commit: este.
- [x] T2 — `scripts/worktree-cleanup-audit.sh` (solo diagnostica) + self-check corriéndolo en vivo. Route: inline. Commit: ae371f53 (tabla real + shellcheck PASS).
- [x] T3 — Hook retire fail-soft + higiene `git worktree prune` (doc + cambio mínimo). Route: inline. Commit: 1d8eb0ce — guard probado: missing → warning + exit 0; presente → passthrough idéntico.
- [x] T4 — Fix `mktemp -d` del test gt: RED (suite con TMPDIR limpio) → GREEN + comment del manifest. Route: inline, test-first real. Commit: 621daf6b — RED 7/15 sin /tmp/opencode, GREEN 22/0 post-fix.
- [x] T5 — Edits `shell-paste-harness` + decisión rename `worktrunk-tea-flow` + `docs/conventions/worktree-cleanup.md`. Route: inline. Commit: 55b15f09 — rename: NO ( historic name, nota en el skill); regla 6 agregada.
- [ ] T6 — Suites + shellcheck + check-odd-plan + check-base-integrity, push, PR draft. Route: inline.

## Log

- L1 — Pedido original (verbatim): "con todo este workflow que hicismos y 'contexto curado' que creamos, crees tener sufiicente informacion para proponer: mejoras en el harness, constraints, cleanup SKILL.md, etc?" Autorización (verbatim): "ejecutemos todo, es una gran idea. Pero requiere su propio worktree. Asi que ejecuta hasta llegar a PR siguiendo estandares ('wts -c feat/<name>', etc etc)".
- L2 — T6 verificación 2026-11-02: suite gt 22/0, shellcheck PASS, check-odd-plan PASS, authored +171/-5 (un solo PR), base-integrity PASS vs forgejo/main@058c38e7. Push BLOQUEADO: `git push forgejo` → `No route to host 192.168.100.243:2222` desde este host (SSH caído; :443 vive). Rama lista; falta push + PR (los hace el operador o cuando vuelva la ruta).
