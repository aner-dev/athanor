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

- [ ] T1 (P0) — Pin actions + least-privilege permissions. Evidence: `publish-crds.yaml:16` (`flux2/action@main`); `checkout@v4` ×6 (`pr-gate.yaml:22,51,80,102`, `publish-crds.yaml:13`, `openbao-ci.yaml:13`); zero `permissions:` blocks (verified via rg). Reference: onedr0p `renovate.yaml` top-level `contents: read` + per-job escalation + SHA pins.
- [ ] T2 (P1) — Checksum curl binaries + DRY setup. Evidence: unchecksummed curl `pr-gate.yaml:30,35,59,64` (mirror `mise.toml`: kustomize 5.7.0, kubeconform 0.8.0); duplicated block `pr-gate.yaml:24-39` vs `:53-68`. Fix via reusable workflow or single matrix job.
- [ ] T3 (P2) — Credential hygiene. Evidence: no `persist-credentials: false` (rg NONE); `REGISTRY_TOKEN` via stdin `publish-crds.yaml:19` (keep, prefer `printf %s`); `$GITHUB_OUTPUT`/`$GITHUB_PATH` compat shims (fine, note Forgejo-native `$FORGEJO_*` as follow-up).
- [ ] T4 (P2) — Retire `openbao-ci.yaml`. Evidence: path absent (`ls configs/security/openbao/` → No such file); `runs-on: docker` matches none of 5 digest-pinned labels (`forgejo-runner/base/helm-release.yaml`); ntfy URL cluster-local unreachable from runner, masked by `|| true`. Decided: delete, do not revive. Verify zero refs before removal.

## Evidence (pre-gathered, Step 0)

- Forgejo Actions security docs (fetched 2026-10-14): `pull_request` token has no write; `pull_request_target` runs in base context; host runners trivially escapable; never print secrets.
- onedr0p/home-ops `main` (fetched 2026-10-14): 4 workflows (image-pull, label-sync, renovate, tag); `renovate-review` SKILL.md 9717 bytes; CalVer `YYYY.M.patch` tag flow (idea only).
- Local: 26 HelmReleases; `platform-crds:latest` push noted, out of scope.

## Progress

- 2026-10-14: tracker drafted + committed to `main` as Step 0 (single-file, no push). All tasks pending; next: human creates `fix/ci` worktree from this base.

## Next step

Human runs `wt`/worktree creation for `fix/ci` from this commit, then T1 starts inside that worktree.
