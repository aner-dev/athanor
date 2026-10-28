# TIL: Workflow-level `stopped`/`duration` lies — per-job table is authority

**Date:** 2026-10-28 · **Saga:** victoriametrics red→green (PRs #183–186)

## What happened

Failed rounds reported workflow-level `stopped`/`duration` of ~1 s while
their jobs had run for minutes (e.g. Scrape 1m24s, Toolchain 6m10s on the
green round 297). A watcher reading the workflow duration concluded
"everything died instantly" for rounds where 8 of 11 jobs had actually
executed fully.

## Surprise

Two compounding lies: (1) the workflow-level timer measures the
scheduling wrapper, not the jobs — one DNS death at checkout stamps 1 s
over minutes of real gate work; (2) a glyph tally over whole output is
unreadable — a watcher counting marks reports green while `tea` prints
failure, and the `❌` inside the PR description documenting the bug counts
as a failure mark too.

## Rule

- Read ONLY lines that name a `.../jobs/<n>` result: `N × Successful in Xs`
  with no `Failing` is the only green reading (per-job durations included).
- A GATE job with no `continue-on-error` passing in CI proves its checker
  exits 0 inside CI (vendored checkout resolved, setup installed every
  tool) — that green is load-bearing evidence, not cosmetic.
- `scripts/ci-watch.sh` implements this: verdict from the per-job table
  (`fj-ex actions jobs`), never from workflow-level fields.
- Recorded in `docs/conventions/forgejo-ci-self-healing.md` §9.
