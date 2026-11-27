# Handoff: T9 job-level lifecycle evidence

Feature: `odd/tasks/ci-observability-hardening.md`. Covered: T9 (S7/S8), S9 statelessness constraint. Date: 2026-11-20.

Upstream probe result (reused from the ROI lane T8, not re-run): `GET /actions/runs/<id>/jobs` returns exactly 12 keys and no timestamps. No hosted API field can supply per-job start/end time, so lifecycle evidence comes from the libpod container list the sampler already reads.

Worker `mwp7idvn-8-0fq6` added `apps/forgejo-runner/base/observability/sampler.py:182` `container_created_epoch()` (Created / CreatedAt / createdAt; epoch seconds, epoch nanoseconds, RFC3339; invalid → None) and a new additive gauge `forgejo_ci_job_age_seconds` at `:285,308` with the existing per-job attributes (`:221-224` equivalent). No cross-cycle dict/cache was added; the only `global` in the file is the pre-existing `RUNNING` flag. The 5 original series and `sampled` semantics are unchanged; an age-only point does not increment `sampled`. Module docstring emission contract updated at `:37`.

Test `tests/observability/test_sampler_job_lifecycle.py` (10 unittest cases, fake PodmanClient, no socket) covers all three creation formats, aliases, invalid/missing values, clamping, unchanged existing series, and two-cycle statelessness. RED before implementation: `Ran 10 tests`, `FAILED (failures=7, errors=4)`, exit 1. GREEN after: `Ran 10 tests`, `OK`, exit 0. Parent re-ran: 10 tests, OK, exit 0; `git diff --check` exit 0.

No live Forgejo/podman call, credential, secret or cluster mutation. Risk: none (additive gauge, no shared contract change).
