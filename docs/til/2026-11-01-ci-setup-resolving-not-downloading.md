# TIL: the 10s CI setup was resolving, not downloading — measure before caching

**Date:** 2026-11-01 · **Track:** ci-perf-cache (#263, #265, #266)

## What happened

`pr-gate` ran 11 jobs at ~150–158 s wall-clock with a ~10–12 s "setup" per
job, assumed to be download-heavy (vendored checkout + python/go/node
installs + schema downloads, zero `actions/cache` anywhere). Three slices
later the bill is itemized from run 502's logs, and the assumption was
wrong: `mise install` measures **2.4–4.5 s/job**, of which exactly one tool
actually installs — `yamllint` rebuilding its venv in the fresh workspace
(~0.5 s) — while the remaining ~2–4 s is backend *resolving*
(`yayamlls resolving 3.0s`). Container create + checkout own the other
~6–8 s. Nothing in that list is meaningfully cacheable.

## Surprise

Three measured facts, same week:

1. **The 6-minute job died a week earlier, elsewhere.** Task 1739
   (`odd/tasks/ci-scrape-gate-perf.md`) caught `scrape-contract` at ~7m14s:
   not downloads either, but 7 blindspot probes (~5m47s) sitting inside the
   GATE. Evicting them to a SIGNAL job left a ~75–120 s slim gate. Same
   lesson as yesterday's `2026-10-31-ci-toolchain-parallel.md` (cache never
   fixes CPU-bound probes) — this file is its setup-side companion.
2. **Identical runs disagreed with each other.** `validate-kubeconform.sh`
   with the datree remote fallback showed valid/skipped counts dancing
   between back-to-back local runs — `raw.githubusercontent` rate-limit
   lottery. Vendoring the 8 missing schemas (#265) didn't just go faster,
   it made validation *deterministic* (coverage PASS, zero gaps, `Invalid:
   0` before and after). A remote fallback in validation is
   nondeterminism with a URL.
3. **The cache math fails with data.** `actions/cache` could at best
   restore the yamllint venv (~0.5 s/job → ~3 s wall-clock, ~2%): version
   resolution isn't action-cacheable, the store is per-pod ephemeral
   (wiped on every HelmRelease reconcile), and the price is a newly
   vendored action plus an 11-job diff. Verdict recorded: **no-build** —
   and the `time -p` lines that produced the numbers stay in the workflow
   as a tripwire.

## Rule

`time -p` the step before pricing the cache. Readout recipe: `fj-ex
actions logs run --run-index N`, attribute each `^real` line to the
nearest preceding `mise … installed` summary (setup) vs `##[group]`
(gate work). Revisit caching only on a setup regression the tripwire
catches — never on a feeling about downloads.

See also: `2026-10-31-ci-toolchain-parallel.md` (CPU, not downloads),
`odd/tasks/ci-perf-cache.md`, `odd/tasks/ci-hermetic-schemas.md`,
`odd/tasks/ci-setup-timing.md`, PRs #263/#265/#266 (139 s wall-clock on
run 501, down from ~150–158 s).
