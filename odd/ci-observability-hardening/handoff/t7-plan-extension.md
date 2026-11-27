# Handoff: T7 plan extension

Feature: `odd/tasks/ci-observability-hardening.md`. Covered: T7 (S5-S9). Date: 2026-11-20.

This lane EXTENDS the existing Active plan instead of creating a second live document: `perf/ci-observability-hardening` had no remaining branch/worktree, and the doc was already on `forgejo/main` with T2/T5/T6 open. New branch `feat/ci-observability-gaps` was created off `forgejo/main@b52c9e386...` with marker `ci-gaps`.

The extension adds S5-S9 (verbatim operator strings plus constraints), tasks T8-T12 (run-level workload watcher, job-level lifecycle timestamps, absent-field verdicts, provider/mirror signals, close checks), and Log L10-L12. Evidence bases reused: `docs/research/ci-runner-providers-eu.md` §7/7b in the ROI lane, read-only explorer handoff `mwp72ijw-6-zm2k`, and the T8 measurement (235 runs / 70.05 h, 8,535 run-min/mo → LOW). No implementation, live probe, credential, secret or cluster mutation was performed.

Checks: `scripts/check-odd-plan.sh` PASS 1/0, `git diff --check` exit 0. Commit `df5f1735 docs(ci): reopen observability hardening for API gaps`.
