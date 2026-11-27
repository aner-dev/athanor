# ci-job-metrics — Mechanics (pilot record)

- **Status:** pilot landed in `main` via #342, corrected by #352, closed by
  #357. Build log: `odd/tasks/ci-job-metrics.md`. Origin story:
  `docs/til/2026-11-09-fan-noise-led-to-ci-observability.md`.
- **Design constraint:** report-only, zero new secrets, no enforcement.

## Problem

Fan noise + polybar at 100% with no number tying "hot machine" to "which
job". Runner 13.2.0 exposes no metrics endpoint and no per-job hook, so
there was heat without attribution.

## Rejected vehicles (one line each)

- **textfile:** needs a writer with a volume mount in every job (blast
  radius: all jobs) or an out-of-repo host cron (snowflake).
- **OTLP from inside the job:** headless collector Service, no cluster DNS
  from jobs, no CNP admission — reasoned, never admitted.
- **API timing:** v17 structs carry step Started/Stopped, but reads need a
  new token — vetoed ("sin secret").
- **cAdvisor / /metrics:** blind to host podman; no job identity anywhere.

## Chosen vehicle

Sidecar in the runner pod over the already-mounted podman socket, sampling
libpod `stats` for `FORGEJO-ACTIONS-TASK-*` containers, pushing OTLP/HTTP
to `otel-collector-agents.otel-collector.svc.cluster.local:4318` through
one CNP lane (`apps/forgejo-runner/base/networking/cnp.yaml`). Everything
in-repo, removable in one PR.

## Corte fino (mechanical details)

- **cpu_cores:** pre/post counter pair over two `stats` reads
  (`total_usage` delta / `system_cpu_usage` delta × cpus). On this host
  `system_cpu_usage` is **0** (k3s/pods cgroup shape), so the pair yields
  `None` — the first cut pushed heartbeat but no CPU series. Fix #352:
  read libpod's own per-payload `cpu` percent and return it / 100.
  A green heartbeat with empty CPU panels is the failure signature.
- **memory working set:** `usage - total_inactive_file`, so page cache
  never masquerades as job memory. Limit intentionally unpaneled (contract
  field, no panel) to avoid implying a cap that does not exist.
- **heartbeat + jobs:** emitted every cycle even with zero jobs. Idle =
  `heartbeat 1, jobs 0, no cpu/mem series` — HEALTHY, not broken. Silence
  is the only failure mode, hence `absent(heartbeat)` (no `up{job}` shape
  can exist for an OTLP push).
- **labels:** `ci_task_id` + raw `container_name`
  (`FORGEJO-ACTIONS-TASK-<id>_WORKFLOW-<hash>_JOB-<name>`) plus OTel
  resource attrs (`service.name`, `scope.name/version`, `k8s.pod.name`).
  The raw task id is kept so a later API join needs no rework.
- **Image + socket:** `python:3.13-alpine@sha256:bf12…` digest-pinned;
  `PODMAN_SOCKET=/run/user/1000/podman/podman.sock` (uid 1000 owned);
  ConfigMap-generated, `disableNameSuffixHash`, read-only mount.

## Live proof (L6, 2026-11-10, cluster athanor)

- Lane: DNS resolves (`10.42.14.126`), TCP :4318 OK from the sampler;
  logs show continuous `pushed N container(s) in 5 metric(s)`.
- VMSingle: both series exist; 2h `query_range` returned **76 cpu series**
  with real `ci_task_id` + `container_name` (Branch-name-GATE,
  Base-integrity-GATE, L2/L3-GATE…).
- `VMRule forgejo-runner-rules` in cluster; `ForgejoCiSamplerSilent`
  `inactive` (correct — heartbeat present); Alertmanager reachable with
  only pre-existing unrelated firing.

## Limits + phase 2

No enforcement by design (a hot job pages nobody). Per-job queue/setup/step
timings via the Forgejo API are still deferred: `/actions/runs/<id>/jobs`
returns 12 keys and no timestamps. The sidecar's raw `task.Id` remains the
join key if an upstream field ever appears.

## Run-level workload watcher (2026-11-20)

`scripts/ci-run-metrics.sh --once` is a report-only watcher over the read-only
`mise run gt:agent -- api 'repos/<repo>/actions/runs?limit=100'` path. It
needs no new token, tolerates the malformed `event_payload` seen in live runs,
and appends one JSONL row with run count, runs/day, status counts, run wall
time, p95/max duration and maximum simultaneous runs. Absent required fields
produce `INCOMPLETE` with exit 2 and **no** state row — never a fake zero.
Offline suite: `bash tests/ci-watch/run-metrics.sh` (26/0).

The watcher also emits a `capabilities` object per row:
`billed_minutes` (`duration`, `runner_id`), `cache_hit` (`cache`,
`cache_hit`) and `step_failure` (`steps`). Each is `INCOMPLETE` with the exact
missing field list today, and flips to `MEASURABLE` automatically if a future
payload contains those keys. Absence is reported, never silently converted
to 0. This closes the Gemini-style question "can CI answer workload/cost?" with
a run-level yes and a field-level no.

`forgejo_ci_job_age_seconds` (gauge, seconds) is now emitted by the sampler
from libpod's container creation timestamp. It adds no cross-cycle state and
does not change the five original series; job wall time is derived at query
time from the age series.

## Provider routing and mirror lag — deferred

No provider-routing, cost or mirror-lag signal is emitted yet. The 72 h
measurement contained only `pr-gate.yaml` runs: no Forgejo→GitHub mirror
workflow, no provider field and no bridge status to compare. Adding those
metrics before a bridge exists would be fiction. Unblock condition: a mirror
workflow plus an authorized status bridge exists; then add a provider label,
a mirror-lag gauge derived from source/target commit timestamps, and alert on
lag in `apps/forgejo-runner/base/observability/rule.yaml`.
