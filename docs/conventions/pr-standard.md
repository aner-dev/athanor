# PR Standard (Forgejo SSOT)

## Source of truth

- **Forgejo is the PR SSOT**: `ssh://git@forgejo.athanor.local:2222/forgejo_admin/athanor.git`.
  Open PRs with `gt`, always with explicit `-R forgejo_admin/athanor` (`-R <owner>/<repo>` in generic text),
  from a branch based on verified `main` HEAD. Agent shape is `mise run gt:agent -- pr create ...` — the wrapper
  `scripts/gt-forgejo.sh` runs inside `gt-agent`, never as its args; humans use the bare wrapper `scripts/gt-forgejo.sh`.
  A `read:organization` error on `pr create`/`pr edit` means the repo was not resolved: add `-R`, never more scopes.
- **Body** follows `.forgejo/PULL_REQUEST_TEMPLATE.md` (What / Why / L1-L4 evidence /
  Flux impact / Fresh-review). Fill every section from observed evidence; no invented greens.
- **Title carries the branch** (Forgejo list hides source branch since #5009/#6522, only `opened by` discriminates): `Title: <type>(<scope>): <subject> [<type>/<slug>]` — e.g. `docs(odd): close tracker [docs/fqdn-egress-postmerge]`. Gate-safe (no title job; conventional regex tolerates trailing text); cost: suffix lands in the `--no-ff` merge subject.
- **Exactly one `type:*` label** per PR (see prefix → label mapping in
  `branch-worktree-naming.md`). Labels live via `gt label list` (verified 2026-10-31) —
  re-verify before requesting review.
- **Required checks: L2 render + L3 schema (GATE)** per `.forgejo/workflows/pr-gate.yaml`
  and `docs/guides/testing-and-validation.md` (scoped-gate doctrine: zero NEW failures
  vs baseline; the baseline is green since the known-red closure, #107, and the doctrine
  still applies if it goes red again). Conditional GATE: ADR lint
  only when `docs/adr/**` changed. Signals (never block): L1 yamllint/yayamlls,
  kube-linter policy, schema coverage. CodeRabbit is optional. No L6 in CI
  (no `flux diff`, no kubeconfig, no cluster access in checks).
- **Fresh-review gate**: diff read in a NEW session (never the implementation session),
  scope matches the linked task, no secret values (names only).
- **Merge execution (agentic)**: the human approves by voice/chat token (`mergeá`/`apruebo`); the agent executes `gt pr merge` through CLI. The Forgejo UI is never the merge path. Risk tier changes which gates and evidence were required, never who executes the merge.
- **Signed commits (GPG + DCO)**: every commit in the PR range is GPG-signed
  (`git log --show-signature <base>...HEAD` all `G`) and carries `Signed-off-by:`
  (`git commit -S -s`). Author = human operator; no AI `Co-Authored-By` trailers.
  Crypto is enforced by Forgejo branch protection (`require_signed_commits`),
  never by a CI job.

## Mirrors are main-only

- `origin` (codeberg), `github` (aner/homelab, portfolio mirror), `github-backup`
  (aner-dev/homelab) consume `main` only — they pull `main`, they are never a PR base.
- Never open a PR against a mirror, never push a feature branch to a mirror for review.
  Feature branches push to Forgejo; mirrors sync after merge to `main`.

## Anti-contamination

- **Base = verified `main`**: `git fetch forgejo && git merge-base --is-ancestor forgejo/main HEAD`
  — rebase onto current `main` before opening. Stacked branches say so explicitly. The PR gate
  now enforces this (`base-integrity` job, ADR-087): `scripts/check-base-integrity.sh --base <ref>`
  fails on an orphan history, on a branch that does not descend from the base, and on files the
  merge would delete; `scripts/check-adr.sh --base <ref>` fails on an ADR number the base already
  allocated. Staleness plus file overlap is reported as a SIGNAL, never a gate.
- **Diff shows only the current work unit**: treat a polluted diff as a base bug —
  retarget or rebase until only this unit appears.
- **One work unit per PR** (`gentle-ai-work-unit-commits`): tests and docs travel with
  the behavior they verify. Each commit tells a story; each PR is rollback-safe alone.
- **Chains**: one honest slicing pass at ~400 lines (`gentle-ai-chained-pr`).
  Every child PR states start/end, prior dependencies, follow-ups, out-of-scope, and a
  dependency diagram marking the current PR with 📍. Do not mix chain strategies after
  choosing one (`feature-branch-chain` vs `stacked-to-main`).

## Upstream implementation

- `gentle-ai-branch-pr` — branch regex, conventional-commit regex, one-`type:*`-label rule.
- `gentle-ai-chained-pr` — 400-line slicing, chain context, strategy tokens.
- `gentle-ai-work-unit-commits` — work-unit splitting, tests/docs with code.

Local paths (gentle-pi install):
`.../gentle-pi/skills/{branch-pr,chained-pr,work-unit-commits}/SKILL.md`.
Upstream rules win on format; this file wins on Forgejo SSOT, mirror policy, and L2+L3 gates.
