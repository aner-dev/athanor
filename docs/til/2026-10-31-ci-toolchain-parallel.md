# TIL: the 6-minute toolchain job was CPU, not downloads — parallelize, don't cache

**Date:** 2026-10-31 · **Track:** ci-gates-fix (fixed by #245)

## What happened

The `Toolchain falsification (SIGNAL)` job took 6m35s with heavy CPU noise,
and the suspicion was `mise install` re-downloading toolchains on every cold
runner, to be fixed with caching. The logs said otherwise: `time -p` showed
checkout + mise + change-detection finishing in seconds (the engine image
bakes the gate tools, and the repo has zero cache steps anywhere), while
380s went into `test-gates-image-tools-blindspots.sh` — 7 sequential probes,
each a full-tree `cp -r` plus a full guard run. There was nothing to cache;
the work was CPU-bound.

## Surprise

Three measured facts from the same session:

1. **The fix already existed, orphaned.** Remote branch
   `test/ci-blindspots-parallel` ("4m10s to ~1m") had no PR. Adopting it
   meant a cherry-pick that conflicted — main had improved the file since
   (base snapshot, exact-string `edit()` helper, guard-missing precheck).
   The resolution kept the incoming concurrent runner *and* HEAD's
   strictness (rc 127 / missing-script and `^FAIL`-assertion checks, applied
   to the buffered per-probe logs). Verified: 7/7 PASS in 54s locally.
2. **Job-level numbers are smaller than script-level ones, and both are
   honest.** Script: 4m10s → 54s (~4.5x). Full job: 6m35s → 2m27s (2.7x —
   checkout, setup and queue don't parallelize). Typical PRs pay ~13s
   because the path gate skips the probes when guard files are untouched;
   only guard-touching PRs run the full suite. No 5x was ever on the table.
3. **Push raced the merge.** #238 merged head `51d51483` while the fix push
   was in flight, orphaning 3 commits. Now a merge-notes line: compare
   `git ls-remote forgejo refs/pull/N/head` against the branch ref before
   merging — equal SHAs or no merge.

## Rule

Profile the step (`time -p` is already in every gate log) before assuming
download costs — cache fixes network-bound repetition, never CPU-bound
probes. Falsification suites parallelize cleanly (independent fixtures) but
keep two properties: full-suite-per-probe (self-maintaining) and
run-plus-assertion strictness (a guard that didn't run proves nothing).

See also: `odd/tasks/ci-gates-fix.md` (spec S3, decision), PR #245,
`tests/scripts/test-gates-image-tools-blindspots.sh` (the runner).
