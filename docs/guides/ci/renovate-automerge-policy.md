# Renovate auto-merge policy

Date: 2026-11-01. Status: policy (implements ADR-015 §Decision 3–4 for the
self-hosted Renovate runtime; ODD `renovate-bot-integration` T3). Scope: how
Renovate PRs flow through the gates and when they land without a human
merge click. Nothing here changes any gate or setting — it constrains
Renovate's configuration surface to what the repo already enforces.

## Non-negotiables (repo facts this policy does not override)

- Auto-merge is armed **per PR by the operator**, never repo-wide: a green
  run without arming stays open (measured #254/#256 vs #257, 2026-10-31 —
  `odd/tasks/auto-merge-contract.md`, `branch-worktree-naming.md:81`). Never
  infer "it merged" from a green run; check the PR state.
- Merge style is `merge --no-ff`, ahead-only on shared branches
  (`update-strategy.md` rule 4). Scope, tracker terminal state and evidence
  are final **at push time**; anything found later goes in a follow-up PR.
- Branch names must match `<type>/<slug>` against the 13-prefix vocabulary
  (`branch-worktree-naming.md`, enforced by the `branch-name` gate job).
  Renovate's default `renovate/*` prefix is **invalid here**.

## branchPrefix

`branchPrefix: "chore/renovate-"` — `chore/` is in the vocabulary, the
`renovate-` infix keeps bot branches greppable, and the suffix carries the
manager/lockfile identity (Renovate default). Slug rules still apply
(lowercase, `[a-z0-9-]`, ≤ ~30 chars where possible); a manager name that
breaks the slug rule must be shortened in the branch template, not exempted.

## Grouping (anti-noise, ADR-015 consequence)

- Group by manager, not by dependency: `helmv3` (one PR per chart or one
  grouped Helm PR), `docker`/`oci` (image tags), `github-actions`
  (Actions pins), `mise`/`asdf` (toolchain), `terraform`/`tofu`
  (`required_providers`). Rationale: one manager = one blast radius and one
  reviewer context; ungrouped defaults would open dozens of same-shape PRs
  per week against the 26 HelmReleases + 30 mise tools + tofu providers.
- Never group across major boundaries: a major bump always rides alone with
  its changelog + migration notes in the PR body.

## Patch / minor / major

| Bump | Lane | Condition |
|------|------|-----------|
| Patch | automerge-eligible | All required checks green **and** the PR armed per-PR by the operator (or the harness, see T6). No human review required, but arming is the review decision. |
| Minor | manual, release-notes required | Human reads release notes; Helm charts additionally need CRD sync verification (`sync-crds` mise task per ADR-015) before merge. |
| Major | never automerge | Dedicated review, migration plan, own PR; rollback plan stated in the PR body before merge. |

`platformAutomerge` stays at Renovate's default (true) so an armed PR can
land itself; the gate is the arming act, not the flag. Forgejo ≥ v10
supports the required branch autodelete path (server is 17.x), and
`default_delete_branch_after_merge` deletes the branch at merge — a later
push would recreate it (auto-merge-contract incident), so post-green pushes
to a bot branch are forbidden; open a follow-up instead.

## Required checks (every Renovate PR, no exceptions)

The pr-gate jobs in force: `branch-name`, `base-integrity`, `render` (L2),
`schema` (L3), plus whichever contract jobs the diff touches
(`values-subset`, `adr-lint`, `diagrams-drift`, `rule-contract`,
`scrape-contract`, `schema-coverage`, `toolchain-falsification`). A Renovate
PR that only bumps pinned versions still renders and validates: L2+L3 run on
every PR by design. `base-integrity` means bot branches rebase onto
`forgejo/main` when the base moves — never merge `main` into a bot branch.

## Merge order

1. Patch groups first (lowest risk, unblocks the queue).
2. `github-actions` pins before workload managers (the gate itself runs on
   Actions output — keep the pipeline's own pins current first).
3. Minor/major strictly oldest-first per manager; no leapfrogging a pending
   minor with a newer patch on the same dependency (rebase, don't stack).
4. Flux image-automation digests (first-party, T7) and Renovate bumps
   (third-party) never touch the same line: `ignorePaths`/manager scoping
   in `renovate.json` keeps the deduplication (T7). A PR touching both is
   rejected and split.

## Rollback

Standard Git `revert` of the merge commit, then Flux reconciles back
(ADR-015 comparison table). No forward-fix on a broken automerge: revert
first, diagnose on `main`, re-land as a new PR through the same gates. If
the revert itself fails a gate, it waits like any other PR — a red revert
is information, not an emergency override.
