# TIL: CI zombie runs — a run with no jobs is platform race, not a verdict

**Date:** 2026-10-28 · **Saga:** victoriametrics red→green (PRs #183–186)

## What happened

Run 294 (PR #183) never populated its jobs: 1 job entry, no result, while
sibling rounds on the same SHA reported normally. It appeared in the middle
of a close+reopen recovery loop.

## Surprise

A run with no jobs looks like the worst possible signal (nothing even
started) but means the least: it is a race artifact of close+reopen —
the reopened run registers while the previous round's jobs are still
tearing down, and the new run object never gets its jobs attached.

## Rule

- Never fix code against a zombie run. Cite it in the trail and move on.
- Prefer `fj-ex --failed-only` rerun over close+reopen: a rerun reuses the
  run object, so it cannot zombie; close+reopen creates a new run object
  per round, which is exactly the surface that zombies.
- Recorded in `docs/conventions/forgejo-ci-self-healing.md` §9.
