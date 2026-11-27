# Handoff: T11 provider/mirror deferral

Feature: `odd/tasks/ci-observability-hardening.md`. Covered: T11 (S7/S8). Date: 2026-11-20.

No provider-routing, cost or mirror-lag metric was emitted. The 72 h measurement contained only `pr-gate.yaml` runs; no Forgejo→GitHub mirror workflow, provider field or bridge status existed. Adding those signals before a bridge exists would fabricate data.

`docs/guides/ci-job-metrics-mechanics.md` now documents: the run-level watcher and its 26/0 offline suite, the `capabilities` object with exact missing fields, the new stateless `forgejo_ci_job_age_seconds` gauge, and the explicit unblock condition for T11 (mirror workflow + authorized status bridge → provider label, mirror-lag gauge from source/target commit timestamps, and an alert in `rule.yaml`). No rule or Grafana panel was added in this slice.

Parent verified the doc edit by direct read; `git diff --check` run at the T12 gate. No credential, live API call, cluster mutation or secret material involved. Risk: none (documentation-only deferral with observable unblock condition).
