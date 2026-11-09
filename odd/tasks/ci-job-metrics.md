# ci-job-metrics — pilot: per-job CI metric emission vehicles

Pilot (time-boxed evaluation, report-only first — no enforcement, no new alerts/rules/dashboards until the vehicle decision lands).
Evaluation question: which emission vehicle gives per-CI-job CPU/timing metrics with job identity cheapest, without new secrets unless explicitly budgeted?
Branch: `pilot/ci-job-metrics` from `forgejo/main@76db1122`. Worktree: `~/workspaces/homelab.pilot-ci-job-metrics`.
Parent tracks: `odd/tasks/ci-perf-cache.md`, `odd/tasks/ci-cache-waste.md` (PR #338 merged).
TDD: n/a (read-only research; no runner). Delivery: none yet — verdict first, implementation slice later as separate decision.

## Specs

- S1 (RSS TIL request): "gracias al ruido de mi CPU + el CPU al 100% de polybar + dias de CI jobs sin ninguno de esos 2 sintomas llegué a esta investigacion e implementacion de una personalized observability en forgejo-runner y mi CI local. <- guarda eso en docs/til en ingles que es content para un RSS."
- S2 (ODD worktree + research-first): "2: tenes contenido suficente para crear el ODD worktree y comitear asi ejecuto entonces? hace el research primero!"
- S3 (research verdicts, explorer evidence): textfile GO cheapest; API timing GO but credential red flag; podman-socket sidecar GO for real per-job CPU, no secret; OTLP-from-job BLOCKED (headless svc, no DNS, no CNP admission); runner daemon native metrics NO-GO at 13.2.0.
- S4 (open fork — user decision, not assumed): credential budget for any new secret material; writer placement (out-of-repo host cron vs in-cluster sidecar).

## Tasks

- [x] T1 (S2; route: delegated-direct; trigger evidence: mapping trigger — 5 vehicles across runner/collector/API/CNP docs): emission-vehicle research via one `gentle-ai-explore` (read-only, web allowed). Evidence in Log L3. Commit: pending (this doc is the commit).
- [ ] T2 (S3Q3; route: direct-inline; trigger evidence: single read-only API probe): settle whether live Forgejo 17.0.1 populates step timings (`GET` single job) and whether `ci-watch.sh:230-233` is stale. Blocked on: human-gated auth for the probe (fj-ex cookie or token — S4). Commit: pending.
- [x] T3 (S4; route: Ask — answered 2026-11-09): DECIDED — credential budget ZERO new secrets (user: "Sin secret"); writer = in-cluster sidecar over the already-mounted podman socket, OTLP push intra-cluster, no auth (final recommendation accepted). API timing (queue/setup/step durations) deferred to phase 2, needs no rework: sidecar keeps raw task.Id for later join. Commit: pending (this commit).
- [ ] T4 (S3Q3+S4; route: direct-inline, mapping delegated to one `gentle-ai-explore` — trigger evidence: mapping trigger, 4 surfaces; the four artifacts are NOT independent writer units because the metric names are one shared contract between script, alert and dashboard): sidecar implementation slice. Evidence in Log L6-L10.
  - [ ] T4.1 sampler: `base/observability/sampler.py` (stdlib-only libpod stats -> OTLP/HTTP JSON gauges) generated into the `forgejo-runner-sampler` ConfigMap by `configMapGenerator` (namespace-pinned, `disableNameSuffixHash`) + sidecar container in the HelmRelease mounted by `advancedMounts` (sidecar only). Commit: pending.
  - [ ] T4.2 egress: one CNP rule, runner -> `otel-collector` namespace :4318 (namespaced lane, ADR-061/081). Commit: pending.
  - [ ] T4.3 alert: `ForgejoCiSamplerSilent` in the existing `forgejo-runner.alerts` group, absent()-based (no `up{job}` series exists for an OTLP push) per `docs/conventions/vm-crd-standard.md`. Commit: pending.
  - [ ] T4.4 dashboard: `ci-jobs` key in the Grafana values `dashboards:` map (file-provisioned, `${datasource}` by name). Commit: pending.
  - [ ] T4.5 docs + evidence: runner README section, this doc's checkboxes/Log, Engram mirror. Commit: pending.

## Log

- L1 (2026-11-09, request verbatim): "gracias al ruido de mi CPU + el CPU al 100% de polybar + dias de CI jobs sin ninguno de esos 2 sintomas llegué a esta investigacion e implementacion de una personalized observability en forgejo-runner y mi CI local. <- guarda eso en docs/til en ingles que es content para un RSS."
- L2 (2026-11-09, request verbatim): "2: tenes contenido suficente para crear el ODD worktree y comitear asi ejecuto entonces? hace el research primero!"
- L3 (2026-11-09, T1 research): runner 13.2.0 has no metrics endpoint/hook (config.example + config.go zero matches; Gitea-fork monitoring docs do NOT apply — watch item). textfile: collector default-enabled upstream but no `--collector.textfile.directory` in node-exporter extraArgs (chart 4.56.1); hostRootFs mounted so `/var/lib/node_exporter/textfile` readable with arg only; writer = CI step needs runner `container.options` volume (blast radius all jobs) vs host cron (new out-of-repo actor). OTLP: svc-agents headless + no cluster DNS from jobs + CNP `fromEntities: cluster` only + default-deny baseline. API: v17.0.1 structs carry step Started/Stopped (`"Set up job"` index 0 → queue/setup derivable); fj-ex scrapes UI, cannot deliver; API reads need new auth (renovate cronjob + external-secret precedent). Sidecar: podman socket already in pod (hostPath + DOCKER_HOST); FORGEJO-ACTIONS-TASK-<id> naming free; CPU needs live sampling; needs CNP egress lane + task→run mapping via API. Rejected: pushgateway (absent), cAdvisor (blind to host podman), Forgejo /metrics (no job identity), SQL exporter (DB creds), log-derived metrics (no vehicle). Full handoff in subagent result; uncertainties: host-source CNP entity unmeasured, sidecar headless reachability reasoned-not-measured, libpod stats-on-exit semantics unfetched.
- L5 (2026-11-09, T4 execution order, request verbatim): "En este worktree, leé odd/tasks/ci-job-metrics.md hasta ## Log inclusive. Es un pilot con research completo (T1) y decisión registrada (T3: sidecar in-cluster, secreto cero). Reconciliá con mem_context + el mirror odd/ci-job-metrics/tasks y continuá desde T4 (slice de implementación del sidecar). Nada a main directo; commits firmados -S -s."
- L4 (2026-11-09, T3 decision, user verbatim): "no veo la necesidad de crear un token nuevo y bao management demand. Sin secret." + "te parece bien?" → agreed: secret-free pilot confirmed. Rationale recorded: sidecar keeps everything in-repo (GitOps, gated, removable in one PR) vs host cron snowflake; reuses mounted socket + allowed OTLP path; zero lifecycle cost; API enrichment later without rework.
