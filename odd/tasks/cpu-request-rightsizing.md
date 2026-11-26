# CPU request right-sizing — the node refuses pods while using 21% of its CPU

Branch: `chore/cpu-request-rightsizing` (`wt switch -c chore/cpu-request-rightsizing --base forgejo/main`).
Delivery: `ask-on-risk`. Test runner: `scripts/validate-kustomize.sh` + `scripts/validate-kubeconform.sh`
+ live by-effect check (Prowlarr schedulable, no new `FailedScheduling`).

## Problem

On 2026-11-26 the `media` namespace stalled: `prowlarr` sat in `ContainerCreating`
with `FailedScheduling: 0/1 nodes are available: 1 Insufficient cpu`, produced 410
`MountVolume.MountDevice failed` events, and ~20 workloads across `media`, `ente`,
`forgejo`, `miniflux`, `grafana`, `headscale` and `openbao` hung in `PodInitializing`.
Longhorn was healthy throughout (`storageAvailable` 275.8 GB of 869.7 GB, zero
unhealthy volumes, CSI plugin Running).

Measured on `athanor-node-01`:

| signal | value |
| --- | --- |
| CPU requests | 11850m of ~12000m allocatable (**98%**) |
| CPU limits | 60700m (505% overcommit) |
| CPU actually used | 2639m (**21%**) |
| memory requests / used | 21864Mi (78%) / 19945Mi (71%) |

Requests are 10–50× the measured usage on the fat workloads, so the scheduler runs
out of **reserved** CPU while half the cores idle. The stall is a capacity
accounting defect, not a storage or networking one.

Request vs usage at diagnosis (mCPU, `kubectl top` instant):

| workload | ns | requests | used |
| --- | --- | --- | --- |
| `instance-manager` (Longhorn) | longhorn-system | 1440 | 115 |
| `vmsingle` | victoriametrics | 510 | 25 |
| `velero` | velero | 500 | 1 |
| `node-agent` | velero | 500 | 1 |
| `valhalla` | routing | 500 | 2 |
| `chaptarr` | media | 500 | 1 |
| `vmagent` | victoriametrics | 310 | 25 |
| `forgejo-runner` | forgejo-runner | 310 | 19 |
| `romm` | media | 300 | 10 |
| 12 further media apps | media | 200 each | 1–3 |

## Specs

- **S1** Total CPU **requests** on `athanor-node-01` drop below **90%** of allocatable
  (from 11850m), leaving room for one Prowlarr-sized pod (200m) plus rollout churn.
  Check: re-measure the sum of `pods[*].spec.containers[*].resources.requests.cpu`
  across all namespaces and compare against `kubectl describe node` allocatable.
- **S2** No workload's CPU request is set below the **p95 of its own measured usage
  over 7 days**, with a **floor of 100m** for always-on HTTP apps and **50m** for
  CronJob-class pods. A request may only land under 100m when the measurement says
  the p95 is under 50m. Check: the p95 value is quoted next to the changed line.
- **S3** Requests never exceed limits, and the pod QoS class is not changed by the
  edit (Burstable stays Burstable; no request is pushed to equal its limit).
  Check: `keda`/`kubeconform` pass and `kubectl get pod -o jsonpath='{.status.qosClass}'`
  matches the class recorded before the change for every touched workload.
- **S4** Every changed value carries a comment with its evidence on the same block,
  in the form `# p95 <value>m over 7d (measured YYYY-MM-DD)`. Check: the comment is
  present for each changed value; no unexplained number.
- **S5** The storage and control planes are **not** in the same commit as the
  application slice: `instance-manager`, `vmsingle`, `vmagent`, `velero` and
  `node-agent` ship separately so a regression reverts alone. Check: two commits,
  each buildable on its own.
- **S6** Prowlarr schedules without `Insufficient cpu` after the change, and no
  workload accumulates `OOMKilled`/`Evicted` from the new values within one hour.
  Check: `kubectl -n media get pod -l app.kubernetes.io/name=prowlarr` is `Running`,
  and `kubectl get events -A --field-selector reason=Evicted` adds nothing new.

## Tasks

- T1 [ ] S1-S6 — this document as commit 1. Route: inline.
- T2 [ ] S2 — measure p95 CPU per workload over 7 days (house MetricsQL, per the
  `observability-query` skill) and record the table in this document. Route: inline.
- T3 [ ] S1-S4 — application slice: `chaptarr`, `valhalla`, `romm`,
  `forgejo-runner`, and the twelve `media` apps sitting at a flat 200m. Target
  `~1000m` freed. Route: worker; one commit.
- T4 [ ] S2-S5 — platform slice: `instance-manager`, `vmsingle`, `vmagent`, `velero`,
  `node-agent`. Route: worker; own commit.
- T5 [ ] S1-S6 — by-effect gate on the live cluster: Prowlarr Running, requests
  under 90%, no new `Evicted`. Route: inline.
- T6 [ ] — PR, body from `.forgejo/PULL_REQUEST_TEMPLATE.md`, L1→L4 evidence green.

## Log

- L1 (user, verbatim): "hay problemas en longhorn? fixealo." — and, on the same
  message, "hace A, B, autorizado" for the PR push and this lane.
- L2 (measured, 2026-11-26): node at 98% requested / 21% used; Longhorn healthy;
  the stall reproducing as `Insufficient cpu` on Prowlarr. Per-workload table above.
- L3 (decision): size requests at p95 with a 100m/50m floor rather than shaving by a
  percentage, because a percentage rule would cut the bursty apps (`beets`,
  `forgejo-runner`) below their real p95 and turn a scheduling bug into a latency bug.
- L4 (decision): platform plane ships separately (S5). `instance-manager` alone holds
  1440m of requests and resizing it means touching Longhorn's instance-manager
  reservation — a storage-plane change must be revertable without the app slice.
