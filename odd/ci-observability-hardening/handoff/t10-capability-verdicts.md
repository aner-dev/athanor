# Handoff: T10 capability verdicts

Feature: `odd/tasks/ci-observability-hardening.md`. Covered: T10 (S7/S8), S9 constraints. Date: 2026-11-20.

Worker `mwp7mmeg-9-lthf` extended `scripts/ci-run-metrics.sh` so every JSONL row carries a `capabilities` object with `billed_minutes`, `cache_hit` and `step_failure` verdicts derived from keys actually present in the fetched payload (`:120-152,248,256`). Missing capabilities emit `{"status":"INCOMPLETE","missing_fields":[...]}` with exact field names (`duration`, `runner_id`; `cache`, `cache_hit`; `steps`); a field-bearing fixture flips them to `MEASURABLE`. No `0`, `null` or `OK` is emitted for an absent capability, and one compact human line is printed per capability.

Tests in `tests/ci-watch/run-metrics.sh` and `tests/ci-watch/fakes/gt-metrics-fake` were extended with the `with-capabilities` variant. RED: `=== Results: Pass=21 Fail=5 ===`, `SOME RED`, exit 1. GREEN: `=== Results: Pass=26 Fail=0 ===`, `ALL GREEN`, exit 0. Parent re-ran the suite: 26/0, exit 0. All original 21 checks remain green, including missing-timestamp exit 2 with unchanged state, API-failure/unparsable INCOMPLETE, read-only argv and help text. `git diff --check` exit 0.

No new API call, credential, secret or live Forgejo contact. Known limitation: verdicts inspect the fetched runs payload and nested job objects; a future API exposing these fields only in a separately fetched `/jobs` response would need a parent-authorized seam extension. Risk: none (report-only).
