# Worktree remote hygiene — branch base, primary remote, and the missing hooks

Three verified defects in the worktree layer, surfaced while creating the
OpenRouter worktrees. They are unrelated to OpenRouter and land as their own
unit. One of them (S1) silently corrupts every PR opened from a worktree.

**Branch:** `feat/llm-usage-observability` (same worktree; own commit and PR)
**TDD:** disabled (docs + config). Checks are `wt config show` and `git` state.

## Specs

- **S1.** Worktrees are created with an explicit canonical base:
  ```
  wt switch --create <branch> --base forgejo/main
  ```
  A bare `wt switch --create <branch>` is forbidden in this repo.
- **S2.** The reason is documented, not folklore: bare `--create` defaults its
  base to the **default branch**, which resolves to the local `main` ref, and
  local `main` can be ahead of `forgejo/main`. A branch cut from local `main`
  carries someone else's unpushed commits into the PR.
  User, verbatim: *"estas seguro que no hay que hacer 'wt switch --create --base
  forgejo' aca en homelab? tuve problemas de conflictos y creo que era un
  'constraint' pending to add to the AGENTS.md y demas partes del harness."*
- **S3.** The constraint appears in both places a future agent or human reads:
  `AGENTS.md` (the `Worktrees are human-only` bullet) and
  `docs/conventions/worktrunk-standard.md`.
- **S4.** The primary-remote mismatch is recorded with its consequence.
  `wt config show` reports `Identifier: github.com/aner-dev/homelab`, i.e.
  worktrunk derives the project identity from the **`github-backup` mirror**,
  not from the canonical `forgejo` remote. Consequences to record: any
  `[projects."..."]` config would be keyed under a mirror's identity, and any
  push-style hook template must never target `github`, `github-backup`, or
  `origin` (codeberg).
- **S5.** `.config/wt.toml` is reconciled with reality. It is **0 bytes** and
  git-tracked, while `docs/conventions/worktrunk-standard.md`'s "Adopted
  capabilities" table claims it holds committed `pre-start` mise trust and
  `pre-merge` L2+L3 gates. Either the hooks are restored or the table is
  corrected — silently leaving the standard describing a file that does nothing
  is the defect.
- **S6.** No hook, alias, or stored approval in this repo pushes feature work to
  a mirror. `AGENTS.md` already says forgejo is canonical; the worktree layer
  must not contradict it.

## Tasks

| ID | Spec | Route | Commit |
|----|------|-------|--------|
| T1 | S1, S2, S3 | inline — 2 docs files | |
| T2 | S4, S6 | inline — audit `wt config approvals list` + record findings | |
| T3 | S5 | **decision needed** — restore hooks vs correct the table | |

T3 needs a user decision before it can be routed: restoring `pre-merge` gates
means committed hooks that run on every workstation and agent, which is a
behavior change, not a docs fix.

## Log

- **L1 (user, verbatim):** "estas seguro que no hay que hacer 'wt switch
  --create --base forgejo' aca en homelab? tuve problemas de conflictos y creo
  que era un 'constraint' pending to add to the AGENTS.md y demas partes del
  harness."

- **L2 (evidence, 2026-10-20, after `git fetch forgejo`):**
  ```
  homelab local main : efae503f
  homelab forgejo/main: d96f66c9
  git rev-list --left-right --count main...forgejo/main  →  1  0
  git log --oneline forgejo/main..main
    efae503f docs(odd): capture rclone data-plane kit as a draft task
  ```
  Local `main` is exactly `forgejo/main` + 1 unpushed commit. The user's memory
  of the constraint is confirmed and the failure mode is reproducible.
  `origin/main` (codeberg) is **591 commits behind** — mirrors lag by design.

- **L3 (evidence):** `wt config show` inside the homelab worktree:
  ```
  PROJECT CONFIG @ .../.config/wt.toml
  ○ Identifier: github.com/aner-dev/homelab
  ↳ Empty file
  ```
  Two facts in three lines: the identifier comes from the `github-backup`
  mirror, and the project config that the standard documents as load-bearing is
  empty.

- **L4 (evidence):** `wt config approvals list` contains stale approvals
  including `git push -u origin "{{ branch }}"` — and in this repo `origin` is
  **codeberg**, a mirror. The homelab `AGENTS.md` forbids pushing feature work
  there. The entries are currently listed as "no longer in project config", so
  they are inert, but they show the shape of the trap.

- **L5 (decision):** the worktrees for this session's OpenRouter work were
  created with `--base forgejo/main` and verified clean:
  ```
  homelab.feat-llm-usage-observability  → d96f66c9, 0 commits vs forgejo/main
  sysadmin.feat-openrouter-harness      → 25e0b00, 0 commits vs forgejo/main
  ```
  Note the deliberate deviation from `AGENTS.md`'s "commit the task to `main`
  before branching": committing to local `main` would have dragged the unpushed
  `efae503f` into the branch. The task documents are committed inside their
  worktrees instead, which satisfies the rule's actual purpose (Step 0 finds the
  spec).

## Applicable checks

- `git rev-list --count forgejo/main..HEAD` on a fresh worktree → `0`.
- `wt config show` output quoted in the doc matches the live output.
- `git ls-files .config/wt.toml` and `wc -c .config/wt.toml` agree with S5.
