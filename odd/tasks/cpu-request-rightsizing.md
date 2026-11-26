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

- T1 [x] S1-S6 — this document as commit 1 (`c45c1db7`). Route: inline.
- T2 [x] S2 — measure p95 CPU per workload over 7 days (house MetricsQL, per the
  `observability-query` skill) and record the table in this document. Route: inline.
- T3 [x] S1-S4 — application slice: `chaptarr` 500m→100m, `valhalla` 500m→100m,
  `forgejo-runner` 300m→150m, and `radarr`/`lidarr`/`mylar3`/`librarr`/`komga`
  200m→100m. **1450m freed**, node at 86.8% of allocatable. Route: worker; one
  commit.
- T4 [x] S2-S5 — platform slice: `instance-manager` 1440m→480m (Longhorn
  `guaranteedInstanceManagerCPU` 12%→4%), `vmsingle` 500m→100m, `vmagent`
  300m→100m. **`velero` and `node-agent` are EXCLUDED from this slice**: another
  lane is actively working on Velero, so their 500m + 500m stays untouched here.
  **1560m freed**, node at 85.8% of allocatable from the live 11860m baseline.
  Route: worker; own commit.
- T5 [x] S1-S6 — by-effect gate, measured on the live cluster 2026-11-26 10:58
  (baseline captured 10:37, before any reconcile):

  | criterion | baseline | after | verdict |
  | --- | --- | --- | --- |
  | S1 node CPU requests | 11850m (98%) | **8950m (74%)**, 3050m free | PASS |
  | S6 `prowlarr` | `ContainerCreating` | `Running`, ready, 0 restarts | PASS |
  | S6 `Evicted` events | 0 | 0 | PASS |
  | S6 `OOMKilled` in `media` | 0 | 0 | PASS |
  | new `Pending` pods | — | none (only pre-existing `personal-site` ImagePullBackOff) | PASS |

  **2900m actually freed, not the 3810m the three commits nominalise.** The gap is
  `instance-manager`: the live Setting CR reads `{"v1":"4","v2":"4"}` but the pod
  still requests 1440m, because Longhorn applies `guaranteedInstanceManagerCPU`
  when it *recreates* the instance-manager, not when the setting changes. The
  remaining 960m arrives at that pod's next recreation (chart upgrade or any event
  that recreates it). Deliberately not forced: deleting a data-plane pod to collect
  a scheduling number is the wrong trade. Data-plane sanity after the reservation
  drop: 35 volumes `healthy`, 38 `unknown` (detached), **0 degraded, 0 faulted**.
  Route: inline.
- T6 [x] — two PRs: #974 (docs) and #975 (values, 4 commits: app plane, platform
  plane, velero/node-agent, lane doc). Both merged and the merge proven by ancestry
  (`938a2ebdd` is an ancestor of `forgejo/main`), not by the merge call's exit code.

## Measurements — T2 (p95 CPU, 7 days)

Backend: house metrics plane `vmsingle-athanor-metrics-db` (ns `victoriametrics`),
reached through `kubectl -n victoriametrics port-forward svc/vmsingle-athanor-metrics-db 8429:8428`
and queried on `http://127.0.0.1:8429` (`svc:8428` is an alias of the container's
8429; endpoint row is `proven-live 2026-11-07` in
`.agents/skills/observability-query/references/endpoints.md`). No auth in-cluster.
Instant query, `GET /api/v1/query`. Measured 2026-11-26, window `[7d]`, subquery step `5m`.

Query shape — one query covering every workload, aggregated to pod level:

```promql
quantile_over_time(0.95,
  (sum by (namespace,pod) (
     rate(container_cpu_usage_seconds_total{
       job="kubelet-cadvisor", container!="",
       namespace=~"media|routing|forgejo-runner"}[5m])))[7d:5m])
```

`job="kubelet-cadvisor"` + `container!=""` is load-bearing, not decoration: the plane
also stores `job="kubelet-resource"`, whose `container=""` series is the pod-level
cgroup total, so summing across both jobs double-counts every pod and invents a
phantom sandbox consumer (measured on `forgejo-runner-6cdff6b8bf-svfdx`: 63.5m of
cadvisor main+sampler against 65.4m of kubelet-resource for the same cgroup).

Replicas roll (11 pods for a 1-replica app over the week), so "p95 max" is the p95 of
the single busiest pod in the window — the value one replica can actually reach — and
"p95 median" is what a stable replica sits at. `kubectl -n <ns> top pod` is shown only
as a same-minute cross-check, never as the p95.

| workload | ns | pods in window | p95 max | p95 median | `top pod` cross-check |
| --- | --- | --- | --- | --- | --- |
| `chaptarr` | media | 12 | 20.0m | 2.3m | 2m |
| `valhalla` | routing | 10 | 13.9m | 1.4m | 2m |
| `romm` | media | 11 | 265.2m | 33.7m | 10m |
| `forgejo-runner` | forgejo-runner | 11 | 130.7m | 100.0m | 1m |
| `radarr` | media | 11 | 17.6m | 1.5m | 1m |
| `lidarr` | media | 11 | 15.7m | 1.4m | 1m |
| `bazarr` | media | 10 | 62.9m | 1.5m | 1m |
| `prowlarr` | media | 10 | 13.5m | 5.9m | 5m |
| `mylar3` | media | 8 | 3.4m | 2.9m | 4m |
| `librarr` | media | 2 | 0.1m | 0.1m | 1m |
| `komga` | media | 11 | 74.6m | 1.8m | 2m |
| `soularr` | media | 10 | 0.8m | 0.7m | 1m |
| `slskd` | media | 10 | 25.9m | 7.5m | 6m |
| `qui` | media | 10 | 4.9m | 4.3m | 4m |
| `tankarr` | media | 0 | — | — | no pod |
| `beets` | media | 0 | — | — | no pod |

No series and no live pod for `tankarr` and `beets` (0 series matched
`container_cpu_usage_seconds_total{pod=~"<name>-.*"}` over the whole window): both are
CronJob-class short-lived pods, so there is no p95 to quote and no instant reading
either — they fall back to the **S2 50m CronJob floor**, stated as a floor, never as a
measurement. (`beets` currently authors 100m in `apps/media/beets/base/cronjob.yaml`;
`tankarr` authors its resources inside the private `tankarr-oci-chart`, not in this repo.)

### Applied (T3) — `max(floor, round_up(p95, 50m))`

| workload | file | request | limit | decision |
| --- | --- | --- | --- | --- |
| `chaptarr` | `apps/media/chaptarr/base/helm-release.yaml` | 500m → 100m | 1000m (unchanged) | p95 20.0m, 100m floor |
| `valhalla` | `apps/routing/base/helm-release.yaml` | 500m → 100m | 4 (unchanged) | p95 13.9m, 100m floor |
| `forgejo-runner` | `apps/forgejo-runner/base/helm-release.yaml` | 300m → 150m | 1000m (unchanged) | p95 130.7m → round up 150m |
| `radarr` | `apps/media/radarr/base/helm-release.yaml` | 200m → 100m | 2000m (unchanged) | p95 17.6m, 100m floor |
| `lidarr` | `apps/media/lidarr/base/helm-release.yaml` | 200m → 100m | 2000m (unchanged) | p95 15.7m, 100m floor |
| `mylar3` | `apps/media/mylar3/base/helm-release.yaml` | 200m → 100m | 2000m (unchanged) | p95 3.4m, 100m floor |
| `librarr` | `apps/media/librarr/base/helm-release.yaml` | 200m → 100m | 1000m (unchanged) | p95 0.1m, 100m floor |
| `komga` | `apps/media/komga/base/helm-release.yaml` | 200m → 100m | 500m (unchanged) | p95 74.6m → 100m |
| `romm` | — | 300m (unchanged) | 1500m | p95 265.2m → 300m: already at target |
| `bazarr` | — | 100m (unchanged) | 1000m | p95 62.9m → 100m: already at target |
| `prowlarr` | — | 100m (unchanged) | 500m | floor already holds |
| `slskd`, `qui` | — | 100m (unchanged) | 1000m | floor already holds |
| `soularr` | — | 50m (unchanged) | 500m | non-HTTP poller at the 50m floor |

Every changed line carries `# p95 <value>m over 7d (measured 2026-11-26)` (S4) and stays
strictly under its limit, so QoS stays Burstable (S3). Freed: **1450m** of requests
(400 `chaptarr` + 400 `valhalla` + 150 `forgejo-runner` + 500 across
radarr/lidarr/mylar3/librarr/komga). Before, `kubectl describe node athanor-node-01`
reported **11860m (98%)** of requests against 12000m allocatable — within 10m of this
plan's 11850m baseline, so the baseline still holds. After: **10410m = 86.8%** of
allocatable, which clears S1 (<90%) and leaves 1390m of headroom for rollout churn
plus the 200m Prowlarr-sized pod. Recount the sum over `Running`+`Pending` pods only —
finished CronJob pods (69 of them here) still carry `requests` and inflate the naive
total to 12470m.

### Applied (T4) — platform slice

Measured the same way as T2, on 2026-11-26, through the same endpoint
(`kubectl -n victoriametrics port-forward svc/vmsingle-athanor-metrics-db 8429:8428`,
`GET http://127.0.0.1:8429/api/v1/query`), same `[7d:5m]` subquery:

```promql
quantile_over_time(0.95,
  (sum by (namespace,pod) (
     rate(container_cpu_usage_seconds_total{
       job="kubelet-cadvisor", container!="",
       namespace=~"victoriametrics|longhorn-system",
       pod=~"vmsingle-athanor-metrics-db-.*|vmagent-vmagent-.*|instance-manager-c2a520af380ef72d19cffd34417cb763"}[5m])))[7d:5m])
```

Five series returned (three rolled `vmsingle` pods, one `vmagent` StatefulSet pod,
one `aio`/`v1` instance-manager pod):

| workload | ns | pods in window | p95 max | p95 median | `top pod` cross-check |
| --- | --- | --- | --- | --- | --- |
| `vmsingle-athanor-metrics-db` | victoriametrics | 3 | 39.9m | 37.7m | 19m |
| `vmagent-vmagent` | victoriametrics | 1 | 46.9m | 46.9m | 53m |
| `instance-manager-c2a520af380ef72d19cffd34417cb763` | longhorn-system | 1 | 170.0m | 170.0m | 152m |

The 510m and 310m in the problem table are POD totals, not container values: the
operator injects a 10m `config-reloader` beside each (`vmsingle` 500m + 10m,
`vmagent` 300m + 10m). Those 10m requests are operator-owned and untouched.

| workload | file | request | limit | decision |
| --- | --- | --- | --- | --- |
| `vmsingle` | `infrastructure/controllers/extended/observability/victoriametrics/base/observability/databases/metrics-db-vmsingle.yaml` | 500m → 100m (pod 510m → 110m) | 2000m (unchanged) | p95 39.9m, 100m floor |
| `vmagent` | `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/vmagent-metrics-collector.yaml` | 300m → 100m (pod 310m → 110m) | 1000m (unchanged) | p95 46.9m, 100m floor |
| `instance-manager` | `infrastructure/controllers/core/storage/longhorn/base/helm-release.yaml` | 1440m → 480m (`guaranteedInstanceManagerCPU` 12% → 4%) | none (unchanged) | p95 170.0m; rule target 200m, see departure below |

The first two follow `max(floor, round_up(p95, 50m))`: both p95s sit under the
100m always-on-daemon floor, so both land on 100m, and both keep a limit well
above the request, so QoS stays Burstable (S3).

**The `instance-manager` value is a deliberate departure from that rule**, and it
is recorded as one. The rule would ask for 200m; because
`guaranteedInstanceManagerCPU` only accepts an INTEGER percentage of the node's
12000m allocatable, the reachable neighbours are 1% = 120m (below the measured
p95 — an S2 violation) and 2% = 240m (1.4× the p95). Neither is the right shape
for this knob. It is not a request for a stateless HTTP daemon: it is the CPU the
storage data plane is **guaranteed** when the node is contended, and its purpose
is to keep volume I/O from stalling precisely when everything else is busy. 1.4×
the p95 leaves no headroom for the scenario the knob exists for — an import or
transcode burst on a node already at 80–90% requests/limits overcommit. **4% =
480m is ~2.8× the measured 7d p95, still frees 960m, and keeps the reservation
meaningful.** Residual risk, named: instance-manager CPU starvation under a
burst, whose symptom is slower I/O, **never data loss** — this is a scheduling
reservation, not a durability setting (replicas, checksums and the backup target
are untouched).

Key name and placement were verified, not guessed: the chart pinned in that file
is `longhorn 1.12.0`, and its cached `values.yaml` carries
`guaranteedInstanceManagerCPU` under `defaultSettings` (documented default
`{"v1":"12","v2":"12"}`), matching the live Setting CR
`guaranteed-instance-manager-cpu` and the existing
`defaultReplicaCount: '{"v1":"1","v2":"1"}'` string-map idiom in the same file.
The arithmetic closes: 12% of 12000m = 1440m, exactly the request observed on the
pod. The InstanceManager CR is `type: aio`, `dataEngine: v1`, so the `v1` key is
the one in force on this node; both keys are kept symmetric.

Every changed value carries its `# p95 <value>m over 7d (measured 2026-11-26)`
comment on the same block (S4).

**Node totals.** T4 frees 400m (`vmsingle`) + 200m (`vmagent`) + 960m
(`instance-manager`) = **1560m** of requests against 12000m allocatable:

- from the **live** baseline `kubectl describe node athanor-node-01` reported at cut
  time (11860m = 98%, i.e. T3 not yet reconciled onto the node): **10300m =
  85.8%**;
- from this document's **post-T3 plan** baseline (10410m = 86.8%): **8850m =
  73.8%**.

Either figure clears S1 (<90%). `velero` and `node-agent` (500m each) are **not**
in this slice — another lane owns Velero — so neither is counted in the 1560m.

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
- L5 (user decision, 2026-11-26): include `velero` and `node-agent` in this lane after
  all — "incluirlos ahora, son la mejor relación". They were excluded while another
  session owned Velero; no PR and no dirty file of that lane existed at the time of
  the decision, and the merge order forces the question.
- L6 (measured, T4b): `node-agent` is 0–1m p95 across five replicas — Kopia data
  movement is I/O bound, so the reservation only reserved idleness. `velero` server
  is 36m p95 on the live replica; one historical replica held **1020m p95** during a
  restore window, which is the one number that keeps the 1000m **limit** intact while
  the request moves to the floor. Requests buy scheduling, limits buy burst: cutting
  the request changes throughput for nobody and gives the node back a core.
- L7 (`capacity-review.yaml` is report-only): the Mediano-tier reference in the values
  comments is a convention, and the capacity jobs are `continue-on-error: true`
  signals, not gates — so the departure is recorded in the file rather than fought
  with the checker.
