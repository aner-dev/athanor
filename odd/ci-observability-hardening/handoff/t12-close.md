# Handoff: T12 close checks

Feature: `odd/tasks/ci-observability-hardening.md`. Covered: T12 (S9). Date: 2026-11-20.

Checks: `tests/ci-watch/run-metrics.sh` 26/0 exit 0; `tests/observability/test_sampler_job_lifecycle.py` 10/10 OK; `python3 -m py_compile sampler.py` exit 0; `check-odd-plan.sh` PASS 1/0; `check-vmrules.sh` 145 rules / 34 files, 1 known baseline, 0 NEW / 0 stale, PASS; `git diff --check` exit 0. `check-doc-links.sh` exit 1 with 6 pre-existing dead-path findings in unrelated docs; the changed guide is not among them.

Branch declared private (`git rev-parse @{u}` fatal). Rule 4 allows rebase; a merge was chosen to preserve recorded SHAs. Merge commit `8abc01c2` from `forgejo/main@9d9e73b7f` is GPG-signed with Signed-off-by. `check-base-integrity --base forgejo/main --all` PASS: descends from base, 0 tree drift, 7 ahead / 0 behind.

Work units: dd583ecc (T8 watcher), a7355bc7 (T9 job-age gauge), fbe00904 (T10 capability verdicts), 1743b8ee (T11 docs deferral). No cluster mutation, secret, credential or live CI run was created. Publishing the PR is the next step under the authorized session; merge still requires the operator token and fresh-session review.
