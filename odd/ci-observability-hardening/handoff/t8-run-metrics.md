# Handoff: T8 run-level workload watcher

Feature: `odd/tasks/ci-observability-hardening.md`. Covered: T8 (S7/S8), S9 constraints. Date: 2026-11-20.

Worker `mwp7cmbg-7-mrox` implemented `scripts/ci-run-metrics.sh:1-226` with the read-only `CI_RUN_METRICS_GT` seam (`:56-60`), tolerant Python sanitizer/aggregator (`:69-218`), explicit `INCOMPLETE` exit-2 guards (`:150-153`) and one JSONL summary row per invocation (`:221`). Offline fixtures/suite: `tests/ci-watch/fakes/gt-metrics-fake:1-57`, `tests/ci-watch/fixtures/runs-metrics.json:1-64`, `tests/ci-watch/run-metrics.sh:1-133`.

RED→GREEN evidence: before implementation the suite failed with `FAIL: script exists (missing: .../scripts/ci-run-metrics.sh)`, `Pass=0 Fail=1`, exit 1. After implementation: `=== Results: Pass=21 Fail=0 ===`, `ALL GREEN`, exit 0; happy path `runs=4`, `total_run_minutes=130.0`, `max_concurrent_runs=2`, `fallback_started_count=1`; missing-timestamp case exits 2 with `required timestamp/status fields absent in 1 run(s)` and leaves the state file byte-identical. `bash -n` clean on all three shell files; `git diff --check` exit 0.

Parent re-ran the suite: same 21/0, exit 0. No live Forgejo call, credential, secret or cluster mutation. No existing command or shared helper was changed. API shape is exercised only through the offline fake; real run is deferred to the watcher's operator invocation.