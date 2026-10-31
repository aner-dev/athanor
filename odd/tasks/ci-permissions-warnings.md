# ci-permissions-warnings — drop dead `permissions:` blocks (Forgejo 17 caveat) + read-only Authorized Integrations verdict

Branch `fix/ci-permissions-warnings`, base `forgejo/main`. TDD off (workflow YAML, no runnable local runner); CI gates are the evidence.
Delivery: one PR, single slice (~15 authored lines forecast + this doc).

## Specs

- **S1** (T1, verbatim): "remové SOLO los bloques `permissions:` (workflow- y job-level) de `.forgejo/workflows/pr-gate.yaml`, `src-build-verify.yaml` y `publish-crds.yaml`. No toques ningún step/job."
- **S2** (T1 delivery): "Commiteá (Conventional Commits), pusheá a `forgejo` solo con mi orden, abrí PR con el body template (`.forgejo/PULL_REQUEST_TEMPLATE.md` vía `--body-file`, nunca `-b`), y mergeá solo con mi orden."
- **S3** (T1 acceptance, verbatim): "runs del PR sin warnings + CI verde."
- **S4** (T2, read-only): "evaluá si algún job necesita API con más alcance que el token automático, y si el runner 13.2.0 soporta minting OIDC (`ACTIONS_ID_TOKEN_REQUEST_URL`). Devolvé veredicto adoptar/no-adoptar Authorized Integrations. Escribilo en el doc, sin commits de implementación."
- **S5** (constraints): "remoto canónico `forgejo`; antes de push corré `scripts/check-base-integrity.sh --base forgejo/main --all`; no imprimas secretos; TDD off (workflows sin runner), rigen CI gates; cerrá cada T con evidencia y `Risk:` al final."
- **S6** (context, verbatim): "Forgejo 17 warnea `Job X or its workflow has a permissions field, which is not supported in Forgejo and will be ignored` en cada run de PR. Los bloques son sintaxis GitHub que Forgejo nunca implementó (siempre ignorados); los jobs corren igual que en 15.x con el token automático. Todo verde hoy."

## Scope

Remove the four `permissions:` blocks (`pr-gate.yaml` workflow-level, `src-build-verify.yaml` workflow-level, `publish-crds.yaml` workflow-level + `publish` job-level) and the now-orphaned comments that describe them, so no comment claims a scoping the file no longer carries. One-line comment fix in `docs/conventions/ci-workflow-standard.md` whose paste-template pointed at `permissions:`.

## Non-scope

Adopting Authorized Integrations, `enable-openid-connect` wiring, runner bump, any secret/PAT rotation, any change to steps, jobs, `uses:`, `env:`, or job order.

## Acceptance

`rg -n '^\s*permissions:' .forgejo/` → no matches (comments may name the key; the key itself must be gone); YAML still parses (`yamllint -c .yamllint`); job ids/step counts/keys identical to base; `scripts/check-base-integrity.sh --base forgejo/main --all` green; PR runs show zero `permissions field` caveats with the same job set and durations as main.

## Tasks

| ID | Spec | Route | State |
|----|------|-------|-------|
| T1 | S1–S3, S5 | inline (≤2 areas: 3 workflows + 1 doc line; mechanical, already understood) | done (S1, S3, S5) |
| T2 | S4, S5 | inline read-only research (no writes outside this doc) | done |
| T3 | S2, S3 | requires human push/merge order — blocked | done 2026-10-31 (see L6) |

## T2 — verdict: do NOT adopt Authorized Integrations (now)

**Q1 — does any job need more API scope than the automatic token?** No.
- No workflow references `forgejo.token`, `GITHUB_TOKEN`, `github.token`, `gh`, or any `FORGEJO`/API endpoint. `rg -n 'GITHUB_TOKEN|github\.token|gh api|/api/|id-token|ACTIONS_ID' .forgejo/workflows/` → only a comment hit (`publish-crds.yaml:11`).
- Every checkout sets `persist-credentials: false`; the automatic token is never even persisted.
- The two write paths (OCI pushes) authenticate with operator-created Actions secrets `REGISTRY_USER`/`REGISTRY_TOKEN` (a PAT) — `publish-crds.yaml:79`, `src-build-verify.yaml:169-174` — not with the instance token. Signing uses `COSIGN_PRIVATE_KEY`/`COSIGN_PASSWORD`.
- Therefore the automatic token's limited capability set is not a bottleneck today; nothing in CI needs the repository/package API beyond what it already does with an explicit credential.

**Q2 — does runner 13.2.0 support OIDC minting (`ACTIONS_ID_TOKEN_REQUEST_URL`)?** Supported, and the runner version is not the gate.
- OIDC ID tokens landed server-side in Forgejo PR #10481 (merged 2026-01-15, shipped in v15): `[actions] ID_TOKEN_SIGNING_ALGORITHM` / `ID_TOKEN_SIGNING_PRIVATE_KEY_FILE` / `ID_TOKEN_EXPIRATION_TIME`.
- Injection is a Forgejo-native workflow key, not `permissions: id-token: write`: `enable-openid-connect: true` at workflow or job level adds `ACTIONS_ID_TOKEN_REQUEST_URL` + `ACTIONS_ID_TOKEN_REQUEST_TOKEN` (Forgejo docs, v17 Actions reference + Security OpenID Connect; and PR #12030/#12038 guards minting to workflows that opted in).
- Deployed server is 17.0.1 (`apps/forgejo/base/helm-release.yaml:81`) with `[actions] ENABLED: true` and **no** `ID_TOKEN_*` override (`apps/forgejo/base/helm-release.yaml:320-321`) → defaults apply (auto-generated signing key, 1 h token lifetime).
- Runner is 13.2.0 (`apps/forgejo-runner/base/helm-release.yaml:61`). The runner only forwards the two server-provided env vars into the job container; neither the runner 13.x release notes nor the docs list a runner minimum for OIDC. **Residual uncertainty (not resolved here, would need one throwaway job):** no local run proves the 13.2.0 runner forwards those vars on this instance — the claim rests on docs plus the fact that env forwarding is generic, not on an observed token.

**Verdict: no-adopt.**
- Nothing needs it (Q1), so adopting would add an admin-owned JWT trust relationship — an integration authenticates as *the user who owns it* — to solve a problem that does not exist, and would be a new attack surface in exchange for zero capability.
- The one credible future use is retiring the long-lived `ci-oci-publish` PAT: Authorized Integrations JWTs cover "Forgejo's APIs, package registry, and Git operations", so a scoped integration could replace `REGISTRY_TOKEN` for the two OCI pushes. That is a separate feature (needs integration creation, capability scoping, audience in-repo, and a real end-to-end push proof), not this slice.
- Prerequisites if it is ever revisited: `enable-openid-connect: true` on the specific job, an Authorized Integration with Source Repository + Workflow + Event restrictions, HTTPS issuer validation, and one observed token fetch through runner 13.2.0.

## Log

- **L1** (user, verbatim): "Tarea: follow-up post-upgrade Forgejo 17 — warnings `permissions:` muertos en workflows. 1. Leé primero el mirror Engram `odd/ci-permissions-warnings/tasks` (obs 1303, proyecto homelab, contenido completo vía `mem_get_observation`) y el doc `odd/tasks/ci-permissions-warnings.md` si existe en tu worktree. Ese doc es tu spec: T1+T2, scope, no-scope, aceptación. 2. Contexto: Forgejo 17 warnea `Job X or its workflow has a permissions field, which is not supported in Forgejo and will be ignored` en cada run de PR. Los bloques son sintaxis GitHub que Forgejo nunca implementó (siempre ignorados); los jobs corren igual que en 15.x con el token automático. Todo verde hoy. 3. T1: remové SOLO los bloques `permissions:` (workflow- y job-level) de `.forgejo/workflows/pr-gate.yaml`, `src-build-verify.yaml` y `publish-crds.yaml`. No toques ningún step/job. Commiteá (Conventional Commits), pusheá a `forgejo` solo con mi orden, abrí PR con el body template (`.forgejo/PULL_REQUEST_TEMPLATE.md` vía `--body-file`, nunca `-b`), y mergeá solo con mi orden. Aceptación T1: runs del PR sin warnings + CI verde. 4. T2 (read-only, sin implementar): evaluá si algún job necesita API con más alcance que el token automático, y si el runner 13.2.0 soporta minting OIDC (`ACTIONS_ID_TOKEN_REQUEST_URL`). Devolvé veredicto adoptar/no-adoptar Authorized Integrations. Escribilo en el doc, sin commits de implementación. 5. Restricciones: remoto canónico `forgejo`; antes de push corré `scripts/check-base-integrity.sh --base forgejo/main --all`; no imprimas secretos; TDD off (workflows sin runner), rigen CI gates; cerrá cada T con evidencia y `Risk:` al final."
- L2 (resume evidence, 2026-10-31): Engram obs 1303 (`odd/ci-permissions-warnings/tasks`, project homelab) read; doc absent from this worktree at base `f3780c08` (= `forgejo/main` tip) → materialized here as branch commit #1. Live tree matches the mirror: 4 blocks at `pr-gate.yaml:20`, `src-build-verify.yaml:20`, `publish-crds.yaml:23,37`.
- L3 (T2, read-only): verdict `no-adopt` recorded above; sources are Forgejo PR #10481 / #12030 / #12038, the v17 Actions reference and Security OpenID Connect pages, and the Authorized Integrations page. No implementation.
- L4 (T1 execution, inline): removed the 4 blocks (`pr-gate.yaml` top-level, `src-build-verify.yaml` top-level, `publish-crds.yaml` top-level + `publish` job-level) and replaced each orphaned "Least privilege" comment with a 3-5 line note stating Forgejo ignores the key (so nobody re-adds it); also fixed the copy-paste template line in `docs/conventions/ci-workflow-standard.md` that pointed at `permissions:`. No step, job, `uses:`, `env:`, `if:` or ordering change.
  - Branch base moved while working (`forgejo/main` f3780c08 → 50ea6a4e, incl. a `src-build-verify.yaml` edit at lines 190-315). Branch had no upstream (private → rebase allowed, update-strategy rule 4), rebased, stash reapplied clean: nothing near the removed blocks.
  - Evidence — structure unchanged, only the keys gone: `yq`-dumped `{top keys, job ids, step counts, job keys}` for base vs worktree, per file; the ONLY diff lines are `"permissions"` (top ×3, `publish` job ×1).
  - Evidence — accepted syntax: `mise exec -- yamllint -c .yamllint .forgejo/workflows/*.yaml` → exit 0, no findings.
  - Evidence — no key left: `rg -n '^\s*permissions:' .forgejo/` → exit 1 (no match).
  - Evidence — slice: `git diff --stat` = 4 files, 16 insertions / 16 deletions (3 workflows + 1 doc line).
  - Not yet provable locally (S3): a PR run showing zero `permissions field` caveats and green CI — needs the push (T3).
- L5 (base-integrity, pre-push gate): `scripts/check-base-integrity.sh --base forgejo/main --all` → PASS (ancestry + tree-drift), 0 intentional deletions. Re-run after the rebase before the push.
- ODD slice metric note: the commit-msg hook reports ~194k authored lines "since origin/main" — that is the codeberg mirror, far behind; the real branch point is `forgejo/main`, so this slice is 2 commits / ~80 authored lines. No chained PR needed (delivery: single PR).
- L6 (T3 closure, 2026-10-31): PR #254, pr-gate run index_in_repo 482 = 11/11 jobs success (same job names as pre-change run 479), merged into main as b9b4d1cc by forgejo_admin using the default merge style (not squash). Post-merge: `git grep -n '^\s*permissions:' forgejo/main -- .forgejo/` → no matches. Note: the Forgejo `permissions field` caveat banner is UI-only — absent from `GET /repos/.../actions/runs/{id}`.

## Risk

- **T1 — Risk: none.** Dead-key removal in 3 workflow files plus one doc comment line. Structure is proven unchanged (job ids, step counts and every other key identical, `yq` before/after), the key was already ignored by Forgejo, and no step/job/`uses:`/`env:` line was touched — nothing else in the repo consumes it. The PR's own CI run is the regression check that would catch a broken workflow.
- **T2 — Risk: none.** Read-only research; no file outside this document changed, no configuration or secret touched.
- **T3 (push/PR/merge) — Risk: item 5 (delivery)** only in the sense that it publishes to the canonical remote; push and merge stay behind explicit human order per S2.
