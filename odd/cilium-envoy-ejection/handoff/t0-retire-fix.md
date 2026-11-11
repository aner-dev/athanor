# T0 handoff — fix worktree-retire.sh tag -m + remoto huérfano

## Qué se hizo
- `scripts/worktree-retire.sh:57`: `git tag "$TAG" "$TIP"` → `git tag -m "backup of '${BRANCH}' at ${TIP} (unmerged work preservation)" "$TAG" "$TIP"`.
- Borrado remoto `forgejo/refine/harness` (autorización explícita del dueño).

## Evidencia por efecto
- `git config --get tag.gpgsign` = `true` (reproduce el fallo original).
- `bash -n scripts/worktree-retire.sh` = syntax OK.
- Merged path: `bash scripts/worktree-retire.sh forgejo/main <wt>` → `is merged into forgejo/main — no backup needed`.
- Unmerged probe: rama `test/retire-tag-probe` en `ba182043`, guard → `Created backup/test-retire-tag-probe-ba182043`; `git tag -l --format='%(objecttype) %(subject)'` = `tag backup of 'test/retire-tag-probe' at ba18204... (unmerged work preservation)` — tag anotado creado bajo `tag.gpgsign true`, lo que antes abortaba con `fatal: no tag message`. Probe limpiado (`git tag -d`, `git branch -D`).
- Pre-delete: `git cherry forgejo/main forgejo/refine/harness` = `- e4ec62fb` (patch-equivalente, ya en main vía #379/#380); `git branch -r --contains e4ec62fb` solo listaba `forgejo/refine/harness`.
- Delete: `git push forgejo --delete refine/harness` → `- [deleted] refine/harness`; post `git ls-remote forgejo 'refs/heads/refine/harness'` vacío.
- `check-base-integrity.sh --base forgejo/main --all` desde el WT: `HEAD ba182043 descends from forgejo/main 89e99ba2, 1 ahead 0 behind, PASS`.

## Lo que no se tocó
- Principal `~/workspaces/homelab` sucio intacto (M fetch-stack + 19 ??) por decisión del dueño.
- Tag real `backup/refine-harness-e4ec62fb` intacto (creado a mano por el dueño en la sesión anterior).

## Siguiente
- T1: fault inducido en disposable-full (k3d-local-dev), receta exacta pendiente.
