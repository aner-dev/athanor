# `increase(kube_pod_container_status_restarts_total)` returns the counter's absolute value at a series boundary — and that value is a boot count, not a restart count

## Context

`odd/tasks/datapath-alerting.md` shipped one alert arm (`DatapathContainerCrashLooping`,
grace 900s) and removed a second, rate-based arm (`DatapathContainerRestartingRepeatedly`)
in PR #1012. L7 left the reason as an **open question**, because the measurement that
killed the arm looked impossible:

```
# instant query, vmsingle (svc/vmsingle-athanor-metrics-db), 2026-11-24T12:15:00Z
kube_pod_container_status_restarts_total{container="cilium-agent"}
  {… container=cilium-agent, instance=10.42.58.240:8080, namespace=kube-system,
     pod=cilium-d62r8, job=kube-state-metrics …} => 6

increase(kube_pod_container_status_restarts_total{container="cilium-agent"}[1h:1m]) => 6
resets(kube_pod_container_status_restarts_total{container="cilium-agent"}[24h])       => 0
```

A boot that other measurements treat as **one** restart appeared to contain six, with no
counter reset. Any future rate arm had to explain this first.

## Surprise

The counter **never moved** inside that hour. All 83 raw samples of the window are the
same number, so the "6" is not growth at all — it is the counter's **absolute value**,
which is a *count of boots*, leaking through `increase()` because the kube-state-metrics
series is born fresh at every boot.

The decisive measurements, in the order the task asked for them. Every block below is a
verbatim query and its verbatim output from vmsingle
(`kubectl -n victoriametrics port-forward svc/vmsingle-athanor-metrics-db 8429:8428`,
`/prometheus/api/v1/query`, `/api/v1/export` for raw samples).

### 1. Label collapse — REFUTED: one series, one instance, one pod in that hour

```
count(count by (instance) (count_over_time(
  kube_pod_container_status_restarts_total{container="cilium-agent"}[1h])))  @ 2026-11-24T12:15Z
  => 1
count(count by (pod) (count_over_time(
  kube_pod_container_status_restarts_total{container="cilium-agent"}[1h])))  @ 2026-11-24T12:15Z
  => 1
count_over_time(kube_pod_container_status_restarts_total{container="cilium-agent"}[1h])
  {… instance=10.42.58.240:8080, pod=cilium-d62r8 …} => 83
```

One `instance` value, one `pod`, 83 samples (41.5 min of a 60-min window at a 30s scrape —
the series starts at the boot, nothing earlier). Label collapse would have shown several
series and it does not. Sum-vs-max is irrelevant here; L7's conclusion holds.

### 2. Multiplicity — REFUTED: no second pod, no second container carrying that restart

The by-pod count above is `1`. The DaemonSet pod name is stable across boots
(`cilium-d62r8` on 11-21 … 11-26), so there is no sibling pod reporting the same event.

### 3. Counter semantics — CONFIRMED, but not as a jump or a reset: it is a cumulative counter that survives the reboot

Raw samples (`/api/v1/export`, `match[]=kube_pod_container_status_restarts_total{container="cilium-agent"}`).
The first sample after each boot already carries the post-boot value, and the value advances
by **exactly one per boot**:

| first sample (UTC) | KSM `instance` | value | note |
| --- | --- | --- | --- |
| 2026-11-19T16:27:23Z | 10.42.103.44:8080 | **0** | pod object recreated (`cilium-vjtgl` → `cilium-d62r8`) |
| 2026-11-20T11:24:20Z | 10.42.225.168:8080 | 1 | boot |
| 2026-11-20T13:12:33Z | 10.42.237.57:8080 | 2 | counter steps with **no** new termination (see below) |
| 2026-11-21T11:57:44Z | 10.42.33.101:8080 | 3 | boot |
| 2026-11-22T11:33:37Z | 10.42.2.36:8080 | 4 | boot |
| 2026-11-23T11:49:29Z | 10.42.206.83:8080 | 5 | boot |
| 2026-11-24T11:33:57Z | 10.42.58.240:8080 | **6** | boot (the control boot) |
| 2026-11-25T11:37:30Z | 10.42.188.144:8080 | 7 | boot |
| 2026-11-26T11:34:56Z | 10.42.243.103:8080 | 8 | boot |

Within any one day the value is **constant** (11-24: 173 raw samples, `6` from 11:33:57 to
22:52:57). The counter is the pod's `restartCount`, and the pod object is not recreated by
a node reboot:

```
kube_pod_created{namespace="kube-system",pod="cilium-d62r8"}   @ 2026-11-22T12:15Z => 1795105626
kube_pod_created{namespace="kube-system",pod="cilium-d62r8"}   @ 2026-11-26T12:15Z => 1795105626
kube_pod_start_time{namespace="kube-system",pod="cilium-d62r8"}                       => 1795105626
# 1795105626 = 2026-11-19T16:27:06Z — the reset to 0 in the table above
```

Same object, same creation time, five boots later. So `restarts_total` is **cumulative over
the pod object's lifetime**, and the number 6 means "this container has been restarted 6
times since 11-19T16:27Z", i.e. six boots — not six restarts in the hour.

The one row that does not fit "one per boot" is the honest footnote of this table, and it is
not explained here: on 11-20 the value steps `1 → 2` between two kube-state-metrics instances
(from `10.42.225.168`, last sample 12:50, to `10.42.237.57`, first sample 13:12) with **no**
second termination behind it —
`max_over_time(kube_pod_container_status_last_terminated_timestamp{container="cilium-agent"}[3h])`
at 11-20T14:00Z reads `1795180288` (11:24:48Z, the post-boot termination, node boot `11:23:11Z`)
on the newest instance, so no termination happened between 11:24:48Z and 14:00Z. The counter has
one step of its own noise on top of the boot count; see the residuals below.

### 4. Did cilium-agent genuinely restart six times in that hour? REFUTED: it restarted once

```
max(node_boot_time_seconds)                  @ 2026-11-24T12:15Z => 1795519894 (11:31:34Z)
time() - max(node_boot_time_seconds)         @ 2026-11-24T12:15Z => 2606s
max_over_time(kube_pod_container_status_last_terminated_timestamp{container="cilium-agent"}[2h])
                                             @ 2026-11-24T12:15Z => 1795519931 (11:32:11Z)
```

One `last_terminated_timestamp`, 37s after boot, and it never changes again that day: one
termination, one container start, and the counter moves 5 → 6 across that single event.
There is no second termination and no CrashLoopBackOff (`DatapathContainerCrashLooping` is
silent at this instant).

### What actually produces the 6: the window contains the series' **first** sample

The rollup treats "no sample before the window" as a value of `0`, so `increase()` becomes
`first_in_window_value - 0`. Proof is a window-boundary scan at the same instant
(2026-11-24T12:15:00Z, the series' first sample is 11:33:57Z, so 41m puts the window start at
11:34:00 — after it — and 42m at 11:33:00 — before it):

```
increase(kube_pod_container_status_restarts_total{container="cilium-agent"}[30m]) => 0
increase(kube_pod_container_status_restarts_total{container="cilium-agent"}[40m]) => 0
increase(kube_pod_container_status_restarts_total{container="cilium-agent"}[41m]) => 0
increase(kube_pod_container_status_restarts_total{container="cilium-agent"}[42m]) => 6
increase(kube_pod_container_status_restarts_total{container="cilium-agent"}[60m]) => 6
```

and the honest instruments disagree with `increase()` over the identical 60m window:

```
first_over_time(kube_pod_container_status_restarts_total{container="cilium-agent"}[1h]) => 6
last_over_time (…)                                                                      => 6
min_over_time  (…)                                                                      => 6
max_over_time  (…)                                                                      => 6
last_over_time(…[60m]) - first_over_time(…[60m])                                        => 0
resets(…[1h])  => 0        delta(…[1h]) => 6        changes(…[1h]) => 1
```

`last - first` is `0`; `delta`/`increase` say `6`; `changes` says `1` for a sequence with no
transitions. `delta`, `increase` and `changes` all fabricate the same movement out of the
counter's absolute value, and `changes` follows the same boundary:

```
changes(kube_pod_container_status_restarts_total{container="cilium-agent"}[1h])
  12:15Z => 1   12:33Z => 1   12:34Z => 0   14:15Z => 0
```

The artifact lives for **exactly one window length**, i.e. the whole boot hour, because the
window keeps containing the first sample until it slides past it:

```
increase(…{container="cilium-agent"}[1h])  11-24 evaluation points
  11:35 → 6   11:40 → 6   11:45 → 6   12:00 → 6   12:05 → 6   12:10 → 6
  12:15 → 6   12:20 → 6   12:25 → 6   12:30 → 6   12:33 → 6
  12:34 → 0   (12:34 - 1h = 11:34:00, the first time the window start is past 11:33:57)
```

It is also **uneven across series**, which is the second surprise. Same instant, same 60m
window, all seven covered containers of the plane — `first_over_time` vs `increase`:

| container | first | `increase` |
| --- | --- | --- |
| cilium-agent | 6 | **6** |
| cilium-operator | 8 | **8** |
| cilium-envoy | 13 | 0 |
| hubble-relay | 41 | 0 |
| longhorn-csi-plugin | 140 | 0 |
| longhorn-manager | 59 | 0 |
| node-driver-registrar | 127 | 0 |

And the arm L7 removed fired on **exactly the fabricated set**, nothing else:

```
sum by (namespace, pod, container) (increase(kube_pod_container_status_restarts_total{
  namespace=~"kube-system|longhorn-system",
  container=~"cilium-agent|cilium-envoy|cilium-operator|hubble-relay|longhorn-csi-plugin|longhorn-manager|node-driver-registrar"
}[1h:1m])) > 3        @ 2026-11-24T12:15Z
  {container=cilium-agent,    pod=cilium-d62r8}                     => 6
  {container=cilium-operator, pod=cilium-operator-75cbb6d94b-jmmfj} => 8
```

Two alerts, two fabricated values, on a boot with one restart per container. The L5 ordering
(`sum by (…)` before `increase()`) does not rescue it — measured above: the fabrication is a
per-series effect, so aggregating first changes nothing.

Residuals, stated because they are not explained: (a) **why** VM's rollup finds a previous value
for `cilium-envoy` (0) and not for `cilium-agent` (6) in the identical window is an internal
rollup-bookkeeping detail not determinable from the data available here; (b) the 11-20 `1 → 2`
step above has no termination behind it. Both are recorded, not papered over — and each is
itself disqualifying for a rate arm (see below).

## What to do next time

**A rate-based restart arm cannot return, and that is now a permanent no, not a "not yet".**
Four reasons, each one measured above:

1. **The unit is wrong.** The counter's absolute value is "restarts since this pod object was
   created", and it increments by exactly one per daily boot (3, 4, 5, 6, 7, 8 on
   11-21 … 11-26), with one step it cannot attribute to any restart (11-20 13:12). The
   fabricated `increase()` — 6 on 11-24, 7 on 11-25, 8 on 11-26 — grows by one per day **with
   zero restarts**. A fixed threshold (`> 3`) is therefore a countdown: it fires every morning
   on the boot alone, and its magnitude rises forever.
2. **It fires precisely where the grace has to be silent, and for longer.** The fabrication
   lasts the full window (11:35 → 12:33 inclusive = 6), so a 900s or 1800s grace delays but
   never removes the page — L7 measured the same expression firing at boot+2606s, and the
   measurements above show it firing for the following hour.
3. **It is not a stable function of the data.** The same query over the same bytes returns
   `6` at `[42m]` and `0` at `[41m]`, and returns `0` for `cilium-envoy` in the identical
   window. Nothing about restarts distinguishes those cases, so no test can pin the arm's
   production behaviour, and no threshold can be justified.
4. **The one honest instrument left is the wrong instrument.** `last_over_time - first_over_time`
   and `min/max_over_time` are correct and both say `0`, but a rule needs `increase()`/`rate()`
   to express "more than N in an hour", and on this metric those two functions are exactly the
   ones that fabricate. `kube_pod_container_status_last_terminated_timestamp` is not a
   substitute either: it is a gauge holding the *last* termination, so any rate over it
   saturates at one event per period.

The arm that remains, `DatapathContainerCrashLooping`, is safe for a reason worth naming:
`CrashLoopBackOff` is an **absolute state** the kubelet sets after repeated failures, not a
derived rate, so it cannot be manufactured by a counter that is merely large. That asymmetry —
absolute state vs derived rate — is the general lesson, not a workaround for this metric.

Diagnostic reflex for the next cumulative counter:

- Check `kube_pod_created`/`kube_pod_start_time` **before** trusting any `increase()`: if they
  do not move across the event window, the counter is cumulative across the event and its
  absolute value is somebody's uptime in disguise.
- Verify growth with `last_over_time(x[W]) - first_over_time(x[W])`, `min_over_time`,
  `max_over_time`, and raw samples from `/api/v1/export`. `increase()`, `delta()` and
  `changes()` all assume a missing pre-window sample means `0`; when a series is (re)born at a
  non-zero value, all three report that value as movement for a full window.
- A per-boot `instance` label change (kube-state-metrics lives in a pod) is what makes the host
  metric series reborn at every boot — the boot *and* the artifact share one timestamp, so the
  two can never be separated by a window.

Related TILs, same family of mistake (a rollup that reports a quantity nobody measured):
`docs/til/2026-11-26-cfs-quota-throttling-is-a-burst-artifact.md` on the same stack, and
`docs/til/2026-11-18-longhorn-firing-not-label.md`.
