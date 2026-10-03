# Feature: Mise Standardization Phase 1 (Convention Only)

**Route:** direct inline (each task touches ≤1 file sequentially; explorer delegation attempted 2026-10-03 and failed — free-tier restriction — fell back to bounded inline reads with disclosure).
**Authorized by:** user via Gentle-Orchestrator Plan — Mise Standardization Phase 1 (all 4 tasks explicitly authorized, including `mise lock --platform linux-x64` prune).
**TDD:** disabled (docs + config + lockfile prune; no test runner applies). Applicable checks: `mise install --locked`, `MISE_SAFE=1 mise lock --bump --dry-run --json`, `git status --porcelain`, `git check-ignore`.
**Delivery strategy:** `single-pr` — doc (~120 lines new) + gitignore (2 lines) + lock prune (large mechanical deletions, naturally exceeds 400-line heuristic; prune is correct solution, no code-golf, no artificial split). Separate work-unit commits per task, never combine docs + lock prune.
**Scope constraint:** sequential inline only. No parallel writers. Stay inside repo. No `~/.config/mise/config.toml`, no secrets reads, no CI/Renovate changes, no version bumps beyond prune.

## Objective

Establish the mise convention: exact-pin by default, single-platform lean lockfile (linux-x64), manual update workflow. No CI changes. No Renovate.

## Problem

`mise.toml` declares intent with mixed selectors (exact pins + one fuzzy `kubectl="1.35"`); `mise.lock` carries multi-platform drift (6–7 platforms/tool) against declared `lockfile_platforms=["linux-x64"]`; no written convention; `mise.local.lock` not ignored.

## Why

Without enforced lock + written selectors policy there is no reproducibility. Convention first, enforcement (CI) later — per prior decision (CI después de convención mise).

## Scope

- T1: create `docs/conventions/tooling-mise.md` (English).
- T2: add `mise.local.lock` (+ sidecar dir) to `.gitignore`; keep `mise.lock` tracked.
- T3: `mise lock --platform linux-x64`; zero version changes or abort.
- T4: validation sequence + separate conventional commits.
- OUT: CI, Renovate, version bumps, global mise config, secrets.

## Checklist

- [x] T1 — Doc: `docs/conventions/tooling-mise.md` exists, English, 5 required sections with exact command strings. Route: inline (1 new file, brief is self-contained).
- [x] T2 — Gitignore: `mise.local.lock` ignored, `mise.lock` still tracked. Route: inline (1 mechanical edit).
- [x] T3 — Prune: DONE via user-approved delete + regenerate (6ba368e). Lean lock: only `platforms.linux-x64`, 32 entries. All 30 pre-existing versions byte-identical; +2 task-header `latest` (kubectl 1.37.1, sops 3.13.3).
- [x] T4 — Verify + commits: 3 separate work-unit commits (ef5d460 docs, db90e18 gitignore, 6ba368e lock). `mise install --locked` exit 1 is pre-existing environmental (68 global-config tools unlocked; project 29/29 OK, identical before/after). Dry-run JSON: 0 pending entries.

## Acceptance criteria

Per plan Tasks 1–4 acceptance blocks. T3 aborts (no commit) on any version move. T4 makes no commit if any validation fails.

## Applicable checks

- `mise install --locked` → exit 0.
- `MISE_SAFE=1 mise lock --bump --dry-run --json` → reviewed, no unexpected entries.
- `git check-ignore mise.local.lock` succeeds; `git check-ignore mise.lock` fails.
- `git status --porcelain` shows only intended files per commit.
- `git diff -- mise.lock` shows only removed non-linux-x64 blocks, zero version changes.

## Progress

- 2026-10-03: Explore done inline (explorer unavailable). Verified: `mise.toml` lockfile=true + linux-x64 + kubectl fuzzy; `mise.lock` v3 multi-platform (179 platform blocks); `.gitignore` ignores `mise.local.toml` but NOT lock; `docs/conventions/tooling-mise.md` absent; `renovate.json` empty; branch `docs/foundation`; dirty worktree (AGENTS.md, mise.lock +20, mise.toml +2, opencode.json) — granular commits will stage only intended files; lock-prune commit will also carry pre-existing worktree teller/kubectl-neat additions (disclosed).
- Pre-existing worktree tool additions (teller 2.0.7, kubectl-neat 2.0.4) match plan context; preserved, not bumped.

## Next step

Phase 1 complete. Open follow-ups (user decides): (1) task-header `latest` (kubectl/sops in rotate-unseal) vs new convention (exact-pin default, latest never infra) — pin headers or amend convention; (2) `mise install --locked` exit 1 from unlocked global-config tools — pre-existing, matters for Phase 2 CI design; (3) commit or drop this tracker (untracked).

## T3 blocker detail (2026-10-03)

- `mise lock --platform linux-x64` (mise 2026.10.0) only refreshes linux-x64 entries; it preserves existing lockfile platforms ("existing lockfile platforms when available" per `mise lock --help`). Zero platform blocks removed (still ~25 per foreign platform).
- Side effect: resolved task-header selectors `kubectl="latest"` + `sops="latest"` (mise/tasks/cluster/rotate-unseal) as NEW entries kubectl 1.37.1 / sops 3.13.3. No existing version moved (30/30 identical). New blocks surgically removed; lock verified byte-equivalent to pre-prune worktree (tools + versions identical, diff vs HEAD back to +20: teller 2.0.7 + kubectl-neat 2.0.4 pre-existing additions).
- Dry-run confirm: `MISE_SAFE=1 mise lock --bump --dry-run --json` lists exactly those 2 would-be additions, nothing else.
- `mise install --locked` exit 1 is pre-existing/environmental: 68 failures all from `[~/.config/mise/config.toml]` global tools with no lock entries (untouched per Non-Goals); project tools: 29 already installed. Reproducible independent of this change (doc + gitignore cannot affect resolution; lock restored identical).
- Likely real prune path: delete `mise.lock` + regenerate (fresh lock uses `lockfile_platforms` + current platform). That is destructive (lock deletion) and needs explicit user confirmation per AGENTS.md; NOT attempted.

## Route declaration

T1: inline (single new file). T2: inline (single mechanical edit). T3: bounded command + inline verification. T4: inline verify + commits. No SDD artifacts; SDD never selected (file count/risk alone never selects SDD).
