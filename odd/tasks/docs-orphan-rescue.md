# docs/orphan-rescue — ODD feature document (Step 0)

Objective: land the 39 orphan commits' files (`101be89..f953c30`, never merged to main) as 5 independent docs PRs, so a fresh `feat/ci` can start from a main containing the doctrine it assumes. Work executes in human-created worktrees/branches; this tracker is Step 0.

Problem: census 2026-10-15 proved all 39 ORPHAN by hash vs `forgejo/main@de16110`; ~20 files genuinely absent (no renames). fix/ci chain already re-applied workflows + 13-prefix table; the rest is pending.

Scope (files re-applied byte-identical from listed source SHAs; verification = blob equality per file):
- A `docs/orphan-a-ci-doctrine`: `docs/conventions/ci-workflow-standard.md` (ff44a12), `docs/guides/ci-runner-images.md` + runner README/images docs (1d10a15), `mise/tasks/system/refresh-athanor-ca` (3e8d931), `scripts/check-schema-coverage.sh` + 2 vendored schemas + D3 note (9cb30d8, ee1ab04, af754e4, 42f95bc), `odd/tasks/ci-image-node.md` refresh (aae9f29, 1a6494a, 0545797). NOTE: `mise.lock`/`mise.toml` gating (68526d6) stays OUT — live lockfile moved on; re-apply only if diff still applies.
- B `docs/orphan-b-oci-build`: `docs/conventions/oci-artifact-standard.md` (fb1c212), `oci-mirror-standard.md` (63672f3), `container-build-standard.md` (c59803f), `docs/adr/075-container-build-engine-buildah.md` (Accepted text from b67701a) + `docs/adr/INDEX.md` row ATOMICALLY (skill adr-author; 075 free in main INDEX), `odd/tasks/oci-publish-crds.md` (af75a00, 05f18e3), `odd/tasks/oci-mirror-execution.md` (0fbf479).
- C `docs/orphan-c-pimalaya`: `docs/guides/pimalaya-ops.md` (3cd9e99), `email-strategy.md` (a0ba83e), `pimalaya-stack.md` (c0380ea), `odd/tasks/feat-pimalaya-pim.md` (dfaf2d1, 979ec50).
- D `docs/orphan-d-skills`: `docs/meta/agentic-learning.md` (40e81fe, a4b561b) + `.agents/skills/agentic-learning-loop/SKILL.md` (a4b561b, f926344), `.agents/skills/forgejo-registry/` (0c14357, 42af084).
- E `docs/orphan-e-process`: `docs/conventions/pr-standard.md` (335a740, 74cab3e), `worktrunk-standard.md` (c5c4f2b, c5a8f94), `worktree-workflow.md` (f953c30). NEVER `.config/wt.toml` (machine-local).

Out of scope: `.config/wt.toml`, `mise.lock`/`mise.toml` (verify-only), any cluster ops (L6 never runs for docs).

Acceptance criteria per group:
- Every file byte-identical to source blob (`git hash-object` == `git rev-parse <src>:<path>`).
- B additionally: `scripts/check-adr.sh` pass (ADR-075 atomic INDEX update).
- `git status` shows only intended files; labels `type:docs`.

Applicable checks: blob-equality verification, structural readback, `check-adr.sh` (B only). No L6.

TDD: off. Source: docs/infra-only, no test runner configured. Ordinary functional checks only.

Delivery strategy: 5 INDEPENDENT PRs (disjoint files, merge in any order), all `type:docs`, base `forgejo/main`. No slicing (each <100 lines except schemas).

Route declaration: direct inline (delegation unavailable — writer model down 2026-10-15; disclosed). Mechanically re-applying known blobs; mapping done by census.

## Tasks

- [ ] A — CI doctrine docs+scripts+schemas (branch `docs/orphan-a-ci-doctrine`)
- [ ] B — OCI/build standards + ADR-075 (branch `docs/orphan-b-oci-build`, check-adr.sh)
- [ ] C — Pimalaya/email docs (branch `docs/orphan-c-pimalaya`)
- [ ] D — Agentic/registry skills (branch `docs/orphan-d-skills`)
- [ ] E — Worktree/PR process docs (branch `docs/orphan-e-process`)

## Progress

- 2026-10-15: tracker drafted + committed to `main` as Step 0 (single-file, no push).
