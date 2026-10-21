# odd/tasks/base-integrity-gates — ODD feature document (Step 0)

Objective: make base integrity machine-verified instead of prose. Four invariants get a mechanical
verdict: **I1** every branch descends from `forgejo/main`; **I2** ADR numbers are a global resource
checked against the base, not just the branch tree; **I3** publish rebased or not at all (staleness +
file overlap is visible before the PR); **I4** local `main` is a fast-forward mirror, never a commit
destination.

Problem: the rules already exist in prose and nothing enforces them, so a whole class of defect
repeats.

| Evidence | Date | Cost |
|---|---|---|
| `feat/secrets-payload-contract` became an **orphan history** (root `cc36b50`, no merge base with `main`); 13 PRs (64–76) were auto-opened one commit each, every one of them deleting ~3,000 lines if merged | 2026-10-19 | 13 PRs closed by hand |
| ADR number collision found **twice**: `085-github-mirror-credential-classes` vs `085-app-template-workload-identity-standard` on base; `086-secret-payload-contract` vs `086-cilium-peer-selection-platform-actors` on base | 2026-10-19 | invisible until after merge |
| 9 worktrees drifted from `main` (2 to 381 commits behind); local `main` was 11 ahead / 61 behind with 5 patch-equivalent duplicates | 2026-10-19 | manual audit + reset |
| Prior incident of the same family: concurrent edits in the shared principal worktree made `checkout -b` land on moving HEADs, one misfire committed onto `main` (Engram obs #555) | 2026-10-14 | rebuild of 5 PRs |
| `AGENTS.md` line "branches are born in worktrees, never in the principal checkout" closed the entry door but is convention only | 2026-10-18 | — |

Root cause is a single sentence: **the PR gate validates the branch in isolation and never
`base ∪ head`**. `check-adr.sh` check 5 (`NNN uniqueness`) scans the worktree tree only, so an ADR
number that collides with the base passes CI on the branch and breaks `main` after merge. Nothing
runs `merge-base --is-ancestor`, so an orphan history crosses the gate silently. Nothing measures
staleness or file overlap, so a branch 358 commits behind looks identical to a fresh one.

Scope (7 files, zero manifests, zero Flux, zero cluster):

- `docs/adr/087-base-integrity-is-machine-verified.md` — new ADR (Highest + 1; 086 is taken by cilium)
- `docs/adr/INDEX.md` — one row in the Docs governance / GitOps domain table
- `scripts/check-base-integrity.sh` — new gate script: `--ancestry` (GATE), `--tree-drift` (GATE),
  `--stale` (SIGNAL)
- `scripts/check-adr.sh` — new `--base <ref>` flag: NNN collision against the base tree
- `.forgejo/workflows/pr-gate.yaml` — new `base-integrity` GATE job; `adr-lint` passes `--base`
- `AGENTS.md` — two Operating Boundaries bullets (I1 verification, I4 main-is-a-mirror)
- `docs/conventions/pr-standard.md`, `worktree-workflow.md`, `update-strategy.md` — commands, closure
  checklist, task-doc-via-PR

Out of scope: git hooks, `.config/wt.toml`, mirror remotes, PR #14 (`fix/openbao-transit`), the
secrets replay, removing the 9 stale worktrees, the `feat/external-secrets` and `fix/forgejo-secrets`
bombs (audited separately).

Acceptance criteria per file:

- `docs/adr/087-*.md` exists, `Status: Proposed`, six mandatory sections per ADR-055, and
  `scripts/check-adr.sh` passes with zero failures
- `docs/adr/INDEX.md` has exactly one new row whose status cell matches the file
- `scripts/check-base-integrity.sh --ancestry` exits non-zero on an orphan head and zero on a
  legitimate branch; `--tree-drift` reports the files a merge would delete; `--stale` exits zero
  always (SIGNAL)
- `scripts/check-adr.sh --base <ref>` fails on a branch whose ADR number exists on the base with a
  different filename, and passes when the number is free
- `pr-gate.yaml` gains one GATE job that runs the script against the PR base ref, and `adr-lint`
  passes `--base`
- `AGENTS.md` has exactly two new bullets after the "Branches are born in worktrees" anchor
- the three conventions carry the exact commands and the task-doc-via-PR rule

Applicable checks: `shellcheck scripts/check-base-integrity.sh scripts/check-adr.sh`,
`scripts/check-adr.sh`, and the real-case regression runs in T6. No L6.

TDD: off. Source: `sdd-init/homelab` (Engram, `strict_tdd: false`, no runner). Ordinary functional
checks only: shellcheck plus the real-case verdicts required below.

Delivery strategy: single PR, one work unit, branch `refine/base-integrity-gates` from `forgejo/main`
(`d96f66c9`). Forecast well under the 400-line budget.

Route declaration: direct inline. Sub-agent delegation is unavailable in this session (permission
denied for the `explore` agent), disclosed instead of silently skipped; the exploration that would
have been delegated was performed inline with file:line evidence
(`pr-standard.md` § Anti-contamination, `worktree-workflow.md` § 5, `update-strategy.md` rule 4,
`check-adr.sh` check 5, `pr-gate.yaml` job list).

Deviation, declared: this task doc is created **inside the feature branch**, not committed to `main`
first. `AGENTS.md` mandates the latter, but that rule is itself a `main`-divergence source (it
produced the 11 local commits this work exists to prevent). T5 moves task docs onto the PR path and
records the change.

## Tasks

- [x] T1 — Author ADR-087 + INDEX row (I1–I4 recorded as machine-verified) — `81ab433b`
- [x] T2 — Write `scripts/check-base-integrity.sh` (`--ancestry`, `--tree-drift`, `--stale`) — `694ddf32`, corrected in `2c243136`
- [x] T3 — Add `--base <ref>` to `scripts/check-adr.sh` (NNN collision against base) — `fdf09a23`
- [x] T4 — Wire both into `.forgejo/workflows/pr-gate.yaml` — `5a537847`
- [x] T5 — Doctrine: `AGENTS.md` bullets + `pr-standard.md` / `worktree-workflow.md` / `update-strategy.md` — `c2c06d11`
- [x] T6 — Real-case evidence: orphan head, ADR collision branch, stale branch, clean branch

## Progress

- 2026-10-19: Step 0 tracker drafted (`199ea3ea`). Base `forgejo/main` = `d96f66c9`.
- Change to the plan, recorded: `--tree-drift` was first written as a diff of "files the base has
  that the head lacks". Measured against `feat/desec-io` (388 commits behind) it produced **150
  phantom deletions** where the real merge deletes none of them — the base had ADDED those files
  after the fork point, and a three-way merge keeps them. Shipped that way, the gate would have
  reddened every legitimately stale branch. Replaced with `git merge-tree --write-tree` (an exact
  in-memory merge) minus the branch's own intentional deletions; ADR-087 §1/§5/Consequences
  corrected to the measured semantics.
- `--ancestry` narrowed for the same reason: an unrelated history fails (git refuses that merge at
  all), while being merely behind is a reported note — gating distance would redden long-lived
  branches the moment `main` moves. Distance is the SIGNAL's job, not the gate's.

## Verification — T6 evidence, run against real objects in this repository

| Case | Command | Observed |
|---|---|---|
| This branch (fresh, 5 commits on base) | `--base forgejo/main --all` | exit 0, PASS |
| Orphan `feat/secrets-payload-contract` (`cc36b50`; base root `4ecdceb`) | `--base d96f66c9 --ancestry --tree-drift` | exit 1, 2 problems: unrelated histories + 14 base files absent |
| `feat/desec-io`, 388 commits behind | `--base d96f66c9 --all` | exit 0, PASS + staleness note; 4 intentional deletions excluded, 0 drift |
| `feat/gh-cli-harness` (real ADR 085 collision) | `check-adr.sh --base d96f66c9` | exit 1: check 7 fails while check 5 stays OK |
| `pr-gate.yaml` resolve step, extracted with `yq` and executed | `GITHUB_BASE_REF` = `main` / `does-not-exist` / empty | `origin/main` / exit 1 / exit 1 — fail-closed, never a silent skip |
| `shellcheck` both scripts, `yamllint pr-gate.yaml`, `check-adr.sh --base forgejo/main` | — | clean; 7/7 checks OK |

Open for the user: ADR-087 ships as `Proposed` — acceptance is theirs.

Pre-existing defect found and **not** fixed here: `docs/adr/068-judgment-day-dual-model.md` has no
INDEX row at all (87 files vs 86 rows; check 6 only verifies INDEX → file, never file → INDEX).

## Next step

PR from `refine/base-integrity-gates` into `forgejo/main`; pushing is the user's call.
