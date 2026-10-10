# ODD Cleanup: tofu dead code + hygiene (no live changes)

**Route:** gentle-orchestrator in a dedicated worktree (branch `refine/tofu`, base = current `main` HEAD at launch). Parallel-safe: owns ONLY `tofu/` deletions/moves of dead code + hygiene reports. Zero overlap with `feat/headscale`, `chore/pr-gate`, `feat/grafana`, `fix/openbao-transit`, `refine/openbao-seal`.
**Authorized by:** user 2026-10-06 (tofu explore: exactly one k8s-writing resource repo-wide, orphan `staging/`, `forgejo/production` example smell, JWT placeholder).
**Launch gate:** none cluster-side (no cluster touch in this track at all — see OUT). Base must build: repo green on arrival recorded.
**TDD:** not applicable. Verification = `tofu validate` + `fmt -check` + read-only `plan` per module, never apply.
**Delivery strategy:** 2–3 work-unit commits (A staging verdict, B forgejo-example verdict, C hygiene report). Conventional commits only, no attribution.
**Delegation mandate (coordinator synthesizes, scouts explore):** coordinator writes ZERO edits before parallel scouts return file:line evidence — scouts return evidence only (callers, state refs, backend configs), coordinator synthesizes. If no subagents available, execute inline in order and record the fallback.
**Scope constraint:** verdicts + deletions of PROVEN-dead code + read-only hygiene ONLY. Explicitly OUT: `tofu/openbao/base/transit_autonseal.tf` (owned by `refine/openbao-seal` item 2 — touching it here would fork the single-origin migration), ANY live Vault content (engines, auth, policies, pki, kvv2 — tofu's lane, healthy, not guilty), ANY `apply`/`destroy`/state-push (plans are read-only evidence; state writes are a different track with backups), parked tracks' files, secret VALUES. AGENTS.md + opencode.json untouched.
**Reference:** branch convention (closed set — `refine/` fits: polish over deployed IaC, no new workload; `refactor/` is not a prefix, never invent one); ADR-014 (tofu provisions, GitOps reconciles — the lens for every verdict below); ADR-046 (external-transit purge — scope boundary for what "transit in tofu" means, do NOT re-litigate here).

## Step 0 — verify inputs (do NOT skip)

1. Dead-code suspects still present as inventoried: `tofu/openbao/staging/` (3 files (iam_oidc.tf, workloads_roles.tf, README.md), no callers, no backend — cannot init standalone), `tofu/forgejo/production/main.tf` ("Example for Stage 2" header, `svalabs/forgejo`, host `forgejo.homelab.local`), `bound_audiences = openbao.yourdomain.com` placeholder in `auth_jwt_oidc.tf`.
2. Dual-management surface re-inventoried: exactly one LIVE k8s-writing resource (`openbao_transit_token` in `transit_autonseal.tf:7`) PLUS one KNOWN-DEAD `kubernetes_service_account` in `staging/iam_oidc.tf:53` pending deletion in Task A — any OTHER second k8s-writing resource outside these two file:line pins is scope creep → STOP and report (`rg 'resource "kubernetes_' tofu/`).
3. Base green: `git status` clean in worktree.

## A — staging/ verdict (delete or relocate, never leave limbo)

1. Prove orphanhood: no module `source` points at `staging/`, no backend/state references it (record the negative evidence with commands).
2. `workloads_roles.tf` content check FIRST: if `base/` already defines the same roles/policies (duplication), staging copy is pure dead → delete dir. If staging holds the ONLY copy of a live map, relocate content to `base/` (keep history via `git mv`, update any doc pointer) — never two homes.
3. `iam_oidc.tf` (AWS OIDC, `my-athanor-backups` ARNs — no AWS exists here): dead unless a caller proves otherwise → delete with the dir.
4. Commit: `refactor(tofu): resolve orphan staging module`.

## B — forgejo/production example verdict (live or template)

1. Evidence: state/backend for this module (ever applied?), `host = "https://forgejo.homelab.local"` vs live `forgejo.athanor.local` (drift smell — record, don't fix DNS here), deploy-key `mirror_key` present on the repo or not.
2. Verdict: live → document what it manages and LEAVE it (no drive-by refactors); template/example never applied → delete, or keep explicitly marked with a header saying so + why.
3. Commit: `refactor(tofu): resolve forgejo example module status`.

## C — hygiene report (read-only plans, fixes are follow-ups)

1. Per module with a backend: `tofu fmt -check`, `tofu validate`, read-only `plan` — record drift list, fix NOTHING (fixes are follow-up tasks with backups, not this track).
2. Record-only: `yourdomain.com` placeholder (JWT/OIDC deferred per headscale scope — OUT, note it and move on).
3. Commit: `docs(tofu): hygiene report across modules` (report file under `tofu/` or extend this task's closing report — decided in-track, one place only).

## Acceptance criteria

- `staging/` resolved: deleted with zero dangling refs, or relocated with single home proven (rg for old path returns zero hits).
- forgejo-example resolved: documented-live or deleted-or-marked, no limbo.
- `fmt -check` + `validate` green on touched modules; plan-drift list recorded as follow-ups, not silent.
- Repo diff touches ONLY dead-code verdicts + hygiene report (no live content, no state, no transit file).
- Follow-ups (NOT this task): transit file migration (refine/openbao-seal owns); any drift C surfaces (each its own fix/ with backups); JWT placeholder (wakes with OIDC track).
