# Handoff T2 — PR chico #1 (adopción runtime, pre-merge)

Diff: `apps/kustomization.yaml` 1 línea — uncomment `- ./renovate/production/`
(comentario actualizado a `feat/renovate-adoption: adopted (...)`).

Gates (worktree `feat/renovate-adoption`, base `forgejo/main` `fe992949`):
- L2 `scripts/validate-kustomize.sh apps/renovate apps` → `PASS: 70 | FAIL: 0 | SKIP (empty): 0`, exit 0.
- L3 `scripts/validate-kubeconform.sh apps/renovate apps` → 70 overlays, 503 recursos (Valid 479, Invalid 0, Errors 0, Skipped 24 de backlog/allowlist), exit 0.
- `scripts/check-base-integrity.sh --base forgejo/main --all` → ancestry PASS, tree-drift PASS (0 deletions), stale SIGNAL sin overlap, exit 0.
- `mise run bao:audit` → 0 errores, 2 warnings pre-existentes allowlisted (linkding/atuin), exit 0.
- Render `kustomize build apps/renovate/production` → 5 recursos: Namespace/renovate, CronJob/renovate, CiliumNetworkPolicy/renovate-cnp, ExternalSecret/renovate-secrets, VMRule/renovate-alerts.
- `platformAutomerge` / `automerge:false` intactos (ningún diff los toca; verificado por `git diff` de 1 línea).

PR: pendiente (push a `forgejo` + `gt pr create` + merge vía `gt` sin auto-merge).
