# fix/ci — ODD feature document (Step 0)

Objective: harden `.forgejo/workflows/` on pin, DRY, and secret hygiene, using onedr0p/home-ops as reference. Work executes in a human-created `fix/ci` worktree, never in this `main` worktree.

Problem: `fluxcd/flux2/action@main` floats, `actions/checkout@v4` floats in 6 spots, curl binaries lack checksums, the setup block is copy-pasted, no workflow sets `permissions:`, and `openbao-ci.yaml` is doubly dead (path `configs/security/openbao/**` does not exist; `runs-on: docker` matches no runner label).

Why: supply-chain and least-privilege gaps in the gate that guards every merge; small scoped fix before any bot (Renovate) multiplies PR volume.

Scope: `.forgejo/workflows/pr-gate.yaml`, `publish-crds.yaml`, `openbao-ci.yaml` (retire). Read-only reference: onedr0p `renovate.yaml` (permissions, SHA pins, `persist-credentials: false`, ephemeral token) and `renovate-review` skill (adapted: kustomize build + kubeconform, `rg`, `tea`).

Constraints:
- forgejo canonical; no pushes to github/origin mirrors; no PRs against them.
- No secret values in code or logs; SOPS/teller files untouched.
- No cluster access from CI (L6 never runs in CI); runner labels stay digest-pinned as-is.
- Worktree rule: implementation commits happen in the `fix/ci` worktree on its branch; this `main` worktree only carries this tracker (Step 0).

Authorized scope: this tracker; in worktree: the 3 workflow files above. Out of scope: Renovate install, PAT creation, runner image changes, `src/` pipelines.

Acceptance criteria:
- No floating `uses:` (SHA + version comment, zizmor-style); least-privilege `permissions:` everywhere.
- Checksums verify curl binaries; setup block exists once.
- `persist-credentials: false` where push is unneeded; no `pull_request_target`.
- `openbao-ci.yaml` deleted with refs verified absent; `git status` shows only intended files.

Applicable checks: `bash scripts/validate-yaml.sh`, structural readback of each workflow diff, `git status --short`. No L6, no cluster.

TDD: off. Source: docs/infra-only feature, no test runner configured. Ordinary functional checks only.

Delivery strategy: ask-on-risk (default). Forecast ~60 authored lines, single PR, no slicing.

Route declaration: direct inline for all tasks (≤2 areas: `.forgejo/workflows/` + runner ref read). Full scout delegation not mandated; evidence already gathered inline (see Evidence). Writer trigger fires per edit batch inside worktree, not here.

## Tasks

- [x] T1 (P0) — Pin actions + least-privilege permissions. Evidence: `publish-crds.yaml:16` (`flux2/action@main`); `checkout@v4` ×6 (`pr-gate.yaml:22,51,80,102`, `publish-crds.yaml:13`, `openbao-ci.yaml:13`); zero `permissions:` blocks (verified via rg). Reference: onedr0p `renovate.yaml` top-level `contents: read` + per-job escalation + SHA pins.
  - Done 2026-10-14 (adapted to live tree): 7× `checkout@v4` → `checkout@11d5960a… # v4.4.0` (pr-gate ×5, publish ×1, openbao ×1); top-level `permissions: contents: read` on all three; publish job escalates `contents: read + packages: write`. No `flux2/action` remains (mise `flux2@2.9.5` owns it). Checks: `rg uses:` no floats; `rg permissions:` 4 blocks; `validate-yaml.sh` on 3 workflows: yamllint pass, yayamlls 3/3 valid. RDD off — no review, ordinary checks only. Commit: `d5bb3a4` (T1 work-unit, no push; hash after amend).
- [x] T2 (P1) — Checksum curl binaries + DRY setup. Evidence: unchecksummed curl `pr-gate.yaml:30,35,59,64` (mirror `mise.toml`: kustomize 5.7.0, kubeconform 0.8.0); duplicated block `pr-gate.yaml:24-39` vs `:53-68`. Fix via reusable workflow or single matrix job.
  - Done 2026-10-14 (adapted: Step-0 evidence predates mise doctrine): `rg curl` over `.forgejo/workflows/` finds only the ntfy HTTP POST in `openbao-ci.yaml:74` (not a toolchain fetch — no checksum applies; dies with T4). No toolchain `curl` remains — `mise install --locked` + `mise.lock` checksums own that per `ci-workflow-standard.md` NEVER/MUST rules. Setup-block repetition (pr-gate ×5) is the canonical copy-paste pattern per that standard — deliberately NOT deduped (no reusable workflow, no 4th file, no scope creep). Hardening: header comment in `pr-gate.yaml` records lockfile-as-checksum + intentional repetition. Checks: `validate-yaml.sh` pr-gate pass (1/1 valid). RDD off — no review. Commit: `2099166` (T2 work-unit, no push).
- [x] T3 (P2) — Credential hygiene. Evidence: no `persist-credentials: false` (rg NONE); `REGISTRY_TOKEN` via stdin `publish-crds.yaml:19` (keep, prefer `printf %s`); `$GITHUB_OUTPUT`/`$GITHUB_PATH` compat shims (fine, note Forgejo-native `$FORGEJO_*` as follow-up).
  - Done 2026-10-14 (adapted: no stdin path exists — publish uses `flux push --creds USER:TOKEN`): `persist-credentials: false` on all 7 checkouts (pr-gate ×5, publish ×1 with comment, openbao ×1); openbao 4× unquoted `>> $GITHUB_OUTPUT` → quoted (matches pr-gate style); verified zero `pull_request_target`; REGISTRY creds kept via `--creds` (never echoed; mise redactions cover `*_TOKEN`; ephemeral-token rotation is a follow-up, out of scope). Checks: `rg persist-credentials` 7 hits; `validate-yaml.sh` 3/3 pass. RDD off — no review. Commit: `e848786` (T3 work-unit, no push).
- [x] T4 (P2) — Retire `openbao-ci.yaml`. Evidence: path absent (`ls configs/security/openbao/` → No such file); `runs-on: docker` matches none of 5 digest-pinned labels (`forgejo-runner/base/helm-release.yaml`); ntfy URL cluster-local unreachable from runner, masked by `|| true`. Decided: delete, do not revive. Verify zero refs before removal.
  - Done 2026-10-14: `rg openbao-ci|version-guardrail` over `.forgejo/ tofu/ scripts/ clusters/ apps/ infrastructure/` → zero runtime refs (only self + unrelated `cluster-issuer-openbao-cilium.yaml` substring); trigger path still absent (real tree is `infrastructure/controllers/core/security/openbao/`); `runs-on` already `debian-slim` (earlier fix) but job can never trigger on a nonexistent path — doubly dead confirmed. Deleted via `git rm`. Remaining docs prose mentions (6 files: 5× `odd/tasks/`, `ci-runner-images.md`) are history/SSOT text, not runtime — follow-up refresh out of scope. Checks: post-delete `rg` in `.forgejo/` zero; `validate-yaml.sh` on 2 remaining workflows pass. RDD off — no review. Commit: `27b32db` (T4 work-unit, no push).

## Evidence (pre-gathered, Step 0)

- Forgejo Actions security docs (fetched 2026-10-14): `pull_request` token has no write; `pull_request_target` runs in base context; host runners trivially escapable; never print secrets.
- onedr0p/home-ops `main` (fetched 2026-10-14): 4 workflows (image-pull, label-sync, renovate, tag); `renovate-review` SKILL.md 9717 bytes; CalVer `YYYY.M.patch` tag flow (idea only).
- Local: 26 HelmReleases; `platform-crds:latest` push noted, out of scope.

## Progress

- 2026-10-14: tracker drafted + committed to `main` as Step 0 (single-file, no push). All tasks pending; next: human creates `fix/ci` worktree from this base.
- 2026-10-14 (resume, fix/ci worktree): read-only resume done — `mem_context` + project-scoped `mem_search("fix-ci")` + `mem_get_observation(555)` for topic `odd/fix-ci/tasks` (minimal Step-0 record, consistent). File missing in this worktree (branch base 101be89 predates main 27a5103 carrying tracker); materialized verbatim from `main:odd/tasks/fix-ci.md` (52 lines). Reconciled vs live tree: mise doctrine (`ci-workflow-standard.md`) already landed — no toolchain curl, no `flux2/action`, `runs-on: debian-slim` everywhere (openbao already fixed), 7× `checkout@v4` (pr-gate ×5 + publish ×1 + openbao ×1), zero `permissions:`/`persist-credentials`. T2/T3 evidence adapted accordingly (lockfile-as-checksum; copy-paste setup is canonical, not to dedup). TDD off (infra-only, no runner). Route: direct inline. RDD: off (clone-local off overrides global on; `review mode status` observed) — record per commit, no review. Delivery: single PR, no slicing (~60 lines forecast). SHA pin: `actions/checkout` v4.4.0 `11d5960a326750d5838078e36cf38b85af677262` (via `git ls-remote`, 2026-10-14).

## Next step

Human runs `wt`/worktree creation for `fix/ci` from this commit, then T1 starts inside that worktree.

## Close-out (fix/ci worktree, 2026-10-14)

All tasks done. Work-unit commits on `fix/ci` (no push, no PR — delivery is the human's decision):
- T1 `d5bb3a4` — fix(ci): pin checkout SHA and least-privilege permissions
- T2 `2099166` — fix(ci): document lockfile-as-checksum and intentional setup repetition
- T3 `e848786` — fix(ci): persist-credentials false and quote GITHUB_OUTPUT
- T4 `27b32db` — fix(ci): retire dead openbao-ci workflow

RDD: off for the whole chain (`review mode status` → clone-local off overrides global on); every task recorded `no review, ordinary checks only`. TDD off per feature doc. `git status` shows only intended files (2 workflows modified + 1 deleted + tracker). Never pushed, never opened PRs, never merged. No secrets printed; no cluster access.
