# Worktree Cleanup Doctrine

How to retire worktrees and branches without losing code. Proven clearing
~150 stale branches (2026-11-02); the mechanical triage lives in
`scripts/worktree-cleanup-audit.sh` (diagnoses only, never deletes).

## Ground truth

- `forgejo/main` + `git ls-remote forgejo` decide. Never the local `main`
  checkout (it drifts) and never remote-tracking ahead/behind counters
  (they lie on tangled histories). `wt`'s "ancestor of main" uses the
  *local* main — re-check every such claim against `forgejo/main`.
- Diagnose first, read-only: `scripts/worktree-cleanup-audit.sh`
  (`--base` override). Columns: dirty files, ancestor of base, fork-depth
  (UNIQ), tip subject, merged-PR guess (`from <branch> into`), remote
  containment.

## The destructive step is `git branch -D`

`wt remove` keeps unmerged branches; only `-D` destroys. Gate every `-D`
on a content proof, in this order:

1. Strict ancestor of `forgejo/main` → safe.
2. Else tip-file diff empty vs `forgejo/main` + the work's PR merged
   (rebased hashes are the norm, not the exception).
3. Else the branch holds unique content → rescue or explicit discard
   (never silent).

## Dirt triage (before any removal)

`git status --porcelain`: regenerable (lockfile churn → `git checkout --`)
vs unique (untracked ODD docs, workdir edits). Unique content is rescued
by committing it on its own branch and keeping the branch as an archive
(precedents: `fix/ci` L6–L11, `fix/ci-fetch-race` L20/L21) — no worktree,
no push required. A dirty worktree `wt remove` refuses is the guard
working, not an obstacle.

## Remotes

`git push forgejo --delete` only after `merge-base --is-ancestor`
proves the remote is contained in the local branch
(`remote(clear-to-delete)` in the audit). A `DIVERGED` remote is never
touched on inference; the open-PR branch is never touched at all.

## Hygiene

- `git worktree prune` + `rmdir` of unregistered empty worktree dirs
  (they accumulate beside real worktrees).
- Old worktrees predate `scripts/worktree-retire.sh`: the `pre-remove`
  hook degrades to a warning there (verify the merge manually) instead
  of aborting with 127 — see `.config/wt.toml`. A present guard script
  that fails still blocks.
- **Post-merge evidence: fold it, don't fork a PR.** A merged PR's branch is
  deleted, so ANY later push recreates the branch and needs its own PR — a
  docs-only commit "recording the evidence" becomes a second review cycle
  (happened twice on 2026-11-16: #546 and #558). When post-merge evidence has to
  be written down (a live probe result, a gate verdict), fold it into the **next
  queued slice's** commit. A standalone docs PR only when nothing is queued, and
  the PR body says why.
- Paste cleanup chains one action per message (see
  `.agents/skills/shell-paste-harness/SKILL.md` rule 6) with a
  verify-after close, so partial runs stay visible.

## Home of the rest

Branch vocabulary and worktree rules:
`docs/conventions/branch-worktree-naming.md`. Close-out flow and review:
`docs/conventions/worktree-workflow.md` (fresh-session review,
`gt pr merge`, `wt remove`).
