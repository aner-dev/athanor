# Datapath alerting — the agent that dies must be the one that alerts

One line: today a terminated datapath agent produces no alert at all; the only observable
symptom is its victims (pods stuck in `PodInitializing`), which is the last link of a chain
whose first link is silent.

Specs quoted from the operator's decision on 2026-11-26 ("Alerta sobre la terminación del
agente de datapath... un hueco de observabilidad concreto y barato de cerrar").

## Specs

- **S1** — An alert fires when a container of the datapath **or storage-boot** plane persists in
  failure. The plane is, at minimum: `cilium-agent`, `cilium-envoy`, `cilium-operator`,
  `hubble-relay`, `longhorn-csi-plugin`, `longhorn-manager`.
  *(Amended by L4: the observed failure is the boot race, and the container that actually
  crash-loops is `longhorn-csi-plugin`.)*
- **S2** — The alert payload names the **namespace, pod, container and reason**, so a reader can
  tell `OOMKilled` from `Error` from `Unknown` without opening the cluster. The 2026-11-26
  incident produced `reason=Unknown, exitCode=255` and nothing said so.
- **S3** — It is delivered to the phone through the ntfy route, following the existing
  alertmanager receiver convention (no new transport, no new topic unless one already exists
  for platform-level events).
- **S4** — It does **not** fire on the expected restart of a daily boot. This cluster is powered
  off and on every day (L4: 8 boots in 7 days, ~08:30 local), which kills ~40 containers
  cluster-wide with `reason=Unknown`; a rule that pages on a restart pages every single morning
  and is muted within a week. What must page is **persistent** failure: a container entering
  `CrashLoopBackOff`, or restarting beyond the expected one per boot.
- **S5** — The rule depends only on cluster state that survives the failure it reports — never
  on the datapath agent answering, and never on the victim pods. An alert that needs the dead
  component to confirm its own death is not an alert.
- **S6** — The rule ships with a test in `tests/observability/rules/` (existing convention:
  `vm-backup-alerts.test.yaml`), and the exact metric names it uses are **proven to exist in
  vmsingle before the rule is authored**, not assumed.

## Tasks

| ID | Spec | Route | What |
| --- | --- | --- | --- |
| T1 | S6 | worker | Prove the metrics exist in vmsingle: `kube_pod_container_status_last_terminated_reason` and `kube_pod_container_status_restarts_total` (kube-state-metrics is present — `tests/observability/expected-targets.yaml`). Record the query and the actual label set (`pod`, `container`, `namespace`, `reason`). If a name differs, the spec is corrected here, not silently in the YAML. |
| T2 | S1,S2,S3 | worker | Author the VMRule next to the existing cilium rules, following `infrastructure/controllers/core/networking/cilium/base/observability/alerts-rules/cilium-rules.yaml` and the ntfy receiver in `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml`. |
| T3 | S4 | worker | Set the threshold and `for:` window against the observed restart cadence, and state the number in a comment so the next person does not re-derive it. |
| T4 | S6 | worker | Add the rule test next to `tests/observability/rules/vm-backup-alerts.test.yaml`, with a passing case (below threshold) and a failing case (termination / threshold crossed). |

## Log

- **L1** (verbatim, operator, 2026-11-26): "Todo lo que mencionas que queda abierto parece
  bastante relevante. Y ya hice la compactación. Así que puedes planear cómo ejecutarlo todo.
  E incluso tenemos la información suficiente para que tires subagentes que se encarguen de
  cada issue en paralelo?"
- **L2** (operator decision, 2026-11-26): wave 1 = "Investigación + alerta + kubeconform".
- **L3** (evidence, this session): the 2026-11-26 kill left `lastState.reason=Unknown`,
  `exitCode=255`; every datapath container restarted within the same minute; no alert fired
  for any of it, in any channel.
- **L4** (evidence, 2026-11-26, MetricsQL over 7d — **corrects L3's framing**): there was no
  selective kill. `node_boot_time_seconds` shows **8 boots in 7 days**, one per day, ~08:30
  local, with 24h02m of uptime between them. Containers across *every* namespace
  (`flux-system` 8, `kube-system` 8, `cert-manager` 5, `victoriametrics` 5, `longhorn-system`
  4, `media`, `rustfs`, `blocky`, …) share the same `last_terminated_timestamp` of
  `2026-11-26T11:33:21Z`: the daily poweroff. `reason=Unknown`/`exit 255` en masse is the CRI
  signature of a node shutdown, not of an agent bug. OOM is **refuted**: node memory available
  stayed 4.7–6.3 GiB, `node_vmstat_oom_kill` never incremented, `container_oom_events_total`
  is empty for the plane. The `8 restarts` of `cilium-agent` are 8 daily reboots.
  Consequence for this task: the alert must survive and *not* page on the boot storm itself.
- **L5** (T1-T4 evidence, 2026-11-26 — carries the S2 and S4 amendments):
  **T1 proved, not assumed.** All three metrics exist in vmsingle under exactly the spec'd names
  (`kube_pod_container_status_last_terminated_reason` 57 series,
  `kube_pod_container_status_restarts_total` 175, `kube_pod_container_status_waiting_reason` 2 with
  `reason="CrashLoopBackOff"`); no rename was needed. Actual label sets: `{namespace, pod, container,
  reason}` for the two `_reason` metrics, `{namespace, pod, container}` for `restarts_total`.
  One label detail matters: `restarts_total` also carries `instance` = the kube-state-metrics POD
  IP, and kube-state-metrics is recreated on every boot (10 distinct values in 7d), so
  `increase()` must be applied to `sum by (namespace, pod, container)` (a subquery) — summed after
  the rollup, cilium-envoy reads 25 restarts/6h against a truth of 8/7d (1 per boot).
  **Measured cadence (7d, 8 boots).** Per boot, inside the boot hour: `cilium-agent` 1,
  `cilium-envoy` 1, `cilium-operator` 1–2, `longhorn-csi-plugin` up to 9,
  `node-driver-registrar` up to 9, `longhorn-manager` up to 8, `hubble-relay` up to 12. The storm is
  bounded: the longest continuous `CrashLoopBackOff` after a boot was 70m
  (`longhorn-csi-plugin`, 2026-11-22) and the last storm restart landed 79m after boot. Outside the
  post-boot window the whole plane restarted **0 times per hour** for 7 days (one 3/h outlier, a
  cilium-operator pod that lived 6h during a rollout).
  **S4 amended, not narrowed.** S4 says a restart "beyond the expected one per boot" must page.
  That is true for `cilium-agent` and false for the storage plane, which restarts up to 9 times
  inside one boot hour — the literal threshold pages every morning, which is the outcome S4 exists
  to prevent. Implemented as a boot-window exclusion instead: a 2h post-boot grace on the
  crash-loop arm (41m of margin over the worst storm) and 3h on the restart arm (2h storm + the 1h
  rate window), with thresholds of `CrashLoopBackOff` sustained 10m and `> 3` restarts/hour outside
  those windows. The grace fails OPEN: if `node_boot_time_seconds` disappears the alert arms stay
  armed (noisy), never silent.
  **S2 amended, explicitly.** The payload names namespace, pod, container and `last_reason`
  (`OOMKilled` / `Error` / `Unknown`), which is the distinction S2 asks for. The exit CODE is not
  in it: `kube_pod_container_status_last_terminated_exitcode` carries the code as that metric's
  VALUE, not as a label, and MetricsQL can only attach a literal string via `label_set()`. Rather
  than invent the value, `exitCode=255` is dropped from the payload; the reason carries the
  classification.
  **Placement and shape.** The rule is `rules/datapath-container-health-rule.yaml` (platform tree:
  the plane spans `kube-system` and `longhorn-system`, so neither workload owns it; a rule under
  `cilium/base/` would make networking the owner of a storage failure). Two alerts —
  `DatapathContainerCrashLooping` and `DatapathContainerRestartingRepeatedly` — both
  `severity=critical` + `alertgroup=infrastructure`, i.e. the existing ntfy route with no new
  transport or topic. Covered containers are S1's six plus `node-driver-registrar` (the other half
  of the CSI chain, `context deadline exceeded` on `/csi/csi.sock`); because it shares a pod with
  `longhorn-csi-plugin`, one pod event can raise two alerts — accepted, not deduped.
  **Harness gap closed.** `tests/observability/run-rule-tests.sh` hardcoded `plane-coverage-rule.yaml`,
  so no other rule could be unit-tested and a test for this rule turned the suite red. The runner now
  reads a `# rule_crd: <repo-relative path>` header per test file and defaults to the old CRD when
  absent (backward compatible; `vm-backup-alerts.test.yaml` is unchanged and still green).
  Rule test: `tests/observability/rules/datapath-container-health.test.yaml`, five cases (boot storm
  stays silent; CLBO pages with its reason; restarts beyond the budget page; one restart stays
  silent; both CSI containers alert separately).
- **L6** (T5 calibration fix, 2026-11-26 — the graces were derived from the wrong path):
  **The defect: a valid rule, silently suppressing.** The rule written in T2/T3 shipped with
  `grace 7200s` on `DatapathContainerCrashLooping` and `10800s` on
  `DatapathContainerRestartingRepeatedly`. It was loaded, vmalert reported `health=ok`, and it
  fired on **nothing**. At `2026-11-22T12:10:00Z` the node had been up 2317s (38m) while
  `longhorn-csi-plugin` had been crash-looping for ~70 minutes and `restarts > 3` was already true
  (`sum by (namespace, pod, container) (increase(...[1h:1m])) = 9`): the query returned
  `status=success, n=0`, and `ifnot (grace)` was the only thing hiding it. Both real incidents
  (11-22 and 11-26) were inside the 2h/3h windows and produced no page in any channel.
  **Root cause of the calibration, not of the rule.** The grace had been sized from the WORST
  observed storm — the longest continuous `CrashLoopBackOff` was 70m (11-22) and the last storm
  restart landed 79m after boot — which encodes "an outage is normal for up to two hours". But
  that storm *was* the incident: 11-22 was a cordoned boot with the CSI plugin looping
  (`docs/research/postmortem-2026-11-26-cordon-csi-outage.md`). A pathological path may not size
  the window in which failures stay quiet.
  **The control-case measurement that fixes the budget.** The healthy path is the 2026-11-24
  control boot: node **not** cordoned, `longhorn-csi-plugin` ready **6 minutes** after boot,
  nothing failed (postmortem §3, three boots, one variable). Grace = **900s (15m)** on the
  crash-loop arm: 2.5x the healthy path — tight enough to page on a 70-minute loop, loose enough to
  ignore the first minutes of a normal boot. The two arms carry **different** graces for a measured
  reason: at boot+15m the restart arm's 1h `increase()` window still contains the boot-storm
  restarts, so at `grace=900` it pages on the healthy 11-24 boot (measured: it fired on
  `cilium-agent` and `cilium-operator` while the node was healthy). Grace = **1800s (30m)** on the
  restart arm covers that rate window without covering the incident. Consequence worth naming: the
  real observation is at boot+38m, the page lands at boot+40m, because 30m grace + 10m `for:` is
  the arm's own latency — the test pins both edges instead of pretending otherwise.
  **Real data, six cells** (both final expressions verbatim, `svc/vmsingle-athanor-metrics-db`,
  `time()` = the stated instant). Expectation was 11-22 both, 11-24 silent, 11-26 both; every cell
  agreed:

  | timestamp (UTC) | `DatapathContainerCrashLooping` (900s) | `DatapathContainerRestartingRepeatedly` (1800s) |
  | --- | --- | --- |
  | 2026-11-22T12:10:00Z | **fires, n=2** — `longhorn-csi-plugin`, `longhorn-manager` | **fires, n=6** — `cilium-agent`, `cilium-operator`, `hubble-relay`, `longhorn-csi-plugin`, `longhorn-manager`, `node-driver-registrar` |
  | 2026-11-24T12:00:00Z | silent, n=0 | silent, n=0 |
  | 2026-11-26T12:10:00Z | **fires, n=1** — `node-driver-registrar` | **fires, n=5** — `cilium-agent`, `hubble-relay`, `longhorn-csi-plugin`, `longhorn-manager`, `node-driver-registrar` |

  **Residual, measured, reported instead of tuned away.** The six required cells agreed, but the
  control boot was probed further and the restart arm does not stay silent there: at
  `2026-11-24T12:15:00Z` (node up **2606s** — the same healthy boot, 900s later than the 12:00Z
  cell) the arm-2 expression **fires on `cilium-agent` and `cilium-operator`**, because the trailing
  hour still holds 6 and 8 storm restarts respectively (`sum by (container) (increase(...[1h:1m]))`).
  The 30-minute grace therefore **delays** that page, it does not remove it. It is defensible as S4
  written — "restarting beyond the expected one per boot" is literally true, the 7-day cadence for
  `cilium-agent` is 1 per boot — and it bounds the constant from above: 7200/10800 suppress the real
  incidents, and no grace makes a 6-restart boot look like a 1-restart boot. What it means for the
  operator is concrete: a boot like 11-24's pages once, ~40 minutes in, on the restart arm only.
  Deciding whether that page is wanted (a 6-restart `cilium-agent` hour is worth knowing about) is a
  separate call; the test suite encodes the shape rather than hiding it.
  **The tests now encode the control, not only the storm.**
  `tests/observability/rules/datapath-container-health.test.yaml` marks its first case
  `HEALTHY-BOOT CONTROL`: the 11-24 boot, nothing in `CrashLoopBackOff`, the plane's one expected
  restart, asserted at boot+20m — outside the 15m crash-loop grace and inside the 30m restart grace.
  With the incident cases at boot+38m/40m it brackets the budget from both sides; the pair
  (silent at boot+38m, firing at boot+40m) pins the restart arm to `(1680s, 1800s]`, so neither the
  shipped 10800 nor the 900 it was first measured against can come back silently.
  **Harness finding the old file got wrong.** vmalert-tool does **not** evaluate `time()` against
  the wall clock; in the committed image (`vmalert-tool:latest`) `time() == 946684800 + eval_time`
  (2000-01-01T00:00:00Z base, verified by recording `time()` at `eval_time: 4m` → `946685040`). L5's
  comment claimed a real wall clock, which is why the tests could only express "far inside" and "far
  outside" the grace (`1` / `9999999999`) and never "boot + 38m" — exactly the gap that let the
  defective constants pass green. Pinning the boot to the clock base makes `elapsed == eval_time`, so
  every case now sits at a stated distance from boot.
  **Proof.** RED first: with the graces temporarily reverted to 7200/10800 the suite failed with
  `got:[]` on `DatapathContainerCrashLooping` at `time: 38m0s` and on
  `DatapathContainerRestartingRepeatedly` at `time: 40m0s` — the production symptom reproduced as a
  test failure. Restored to 900/1800: `tests/observability/run-rule-tests.sh` → both files `SUCCESS`,
  "all rule tests passed". `scripts/check-vmrules.sh` → `0 NEW, 0 stale`, exit 0.
  `scripts/validate-kustomize.sh` → `PASS: 295 | FAIL: 0 | SKIP (empty): 4`.
- **L7** (T5 follow-up, operator decision, 2026-11-26 — the rate arm is removed):
  **Decision.** `DatapathContainerRestartingRepeatedly` is **deleted** from the VMRule. This is a
  deliberate reduction in coverage, not an oversight. The surviving arm is
  `DatapathContainerCrashLooping`, unchanged from its T5 calibration: grace **900s**, `for: 10m`,
  payload naming namespace/pod/container/`last_reason`.
  **Why: the input metric cannot separate a healthy boot from an outage.** Arm 2 was measured on the
  healthy 2026-11-24 control boot and it pages there, later than the 12:00Z cell: at
  `2026-11-24T12:15:00Z` (node up 2606s, no cordon, nothing failed) the expression returns
  `cilium-agent` and `cilium-operator`. Raising the grace from 900 to 1800 only moved that page
  ~15 minutes. The measurement that settles it is **not** about this rule's aggregation (operator,
  verbatim): at `2026-11-24T12:15:00Z` for `cilium-agent` there is exactly **one** series
  (`instance=10.42.58.240:8080`), its value is **6**, `increase` over `[1h:1m]` is **6**, and
  `resets` is **0**. One series means sum-vs-max is irrelevant, so the counter genuinely grows by 6
  inside the hour of a boot that other derived measurements treat as a single restart. No grace
  turns a 6-restart boot into a 1-restart boot, and a page that fires on a healthy boot is muted
  within a week — the exact outcome S4 exists to prevent. Fewer, explainable rules beat one more
  rule and a page nobody trusts.
  **Coverage after this change, stated plainly.** This rule pages on **CrashLoopBackOff only**
  (sustained 10m, outside the 15-minute post-boot grace). Both real incidents — 2026-11-22T12:10Z and
  2026-11-26T12:10Z — are CrashLoopBackOff and both still fire. A container that keeps restarting
  *without* ever entering CrashLoopBackOff is **not paged** by this rule; that blind spot is the
  accepted price of removing arm 2, and it is why the open question below is a gate rather than a
  curiosity. L6's arm-2 rows (the "n=6" / "n=5" cells and the 7200/10800 comparison) describe a rule
  that no longer exists; its arm-1 rows stand.
  **Open question, unanswered on purpose.** Why does `kube_pod_container_status_restarts_total` grow
  by **6** in the hour of the 2026-11-24 boot, when other derived measurements treat that boot as a
  single restart (L5's 7-day cadence is 1 per boot for `cilium-agent`; L4 counts the 8 restarts as
  8 daily reboots)? Candidate explanations are *not* recorded here because none was tested: this
  needs its own investigation (per-pod series over the boot hour, kube-state-metrics pod identity and
  `_created` values, whether the metric counts CRI container re-creations inside one pod rather than
  process restarts) before any rate-based alert is reintroduced. Whoever brings a rate arm back must
  answer this first, and must keep the `sum by (namespace, pod, container)` **before** `increase()`
  ordering recorded in the rule header.
  **Re-proof after the removal.** RED first: with the grace temporarily restored to 7200 the runner
  fails on the arm-1 incident case — `alertname: DatapathContainerCrashLooping, time: 38m0s`,
  `exp:[1]`, `got:[]` — and only that assertion. Restored to 900:
  `tests/observability/run-rule-tests.sh` → both files `SUCCESS`, "all rule tests passed".
  Real data, the surviving expression verbatim against vmsingle:
  `2026-11-22T12:10:00Z` fires n=2 (`longhorn-csi-plugin`, `longhorn-manager`),
  `2026-11-24T12:00:00Z` silent n=0 (node up 1706s, inside the grace),
  `2026-11-24T12:15:00Z` silent n=0 (node up 2606s, past the grace, nothing in CrashLoopBackOff —
  this is the control that removed arm 2, and it is silent on the surviving arm),
  `2026-11-26T12:10:00Z` fires n=1 (`node-driver-registrar`).
  Test file: five cases, the healthy-boot control first, every assertion on the one surviving arm.
  `scripts/check-vmrules.sh` → `0 NEW, 0 stale`, exit 0. `scripts/validate-kustomize.sh` →
  `PASS: 295 | FAIL: 0 | SKIP (empty): 4`.
- **L8** (L7's open question, answered, 2026-11-26 — **L7 is closed; the rate arm does not come
  back**): `docs/til/2026-11-26-restarts-total-counts-boots-not-restarts.md` carries the whole
  argument and every query. Verdict in one line: the counter never moved inside the hour — all 83
  raw samples of the window are `6`, `last - first = 0`, `resets = 0` — so `increase()`'s `6` is
  the counter's **absolute value**, which is a *boot count* (pod object `cilium-d62r8` created
  `2026-11-19T16:27:06Z`, value `3,4,5,6,7,8` on 11-21…11-26, one per boot), leaked through the
  rollup because the kube-state-metrics series is reborn at its absolute value every boot (the
  `instance` label is the KSM pod IP).
  **The four candidates, in the order this task set them.** (1) Label collapse — **refuted**:
  `count(count by (instance) (count_over_time(...[1h])))` at `2026-11-24T12:15Z` is `1`, and by
  `pod` is `1`; one series, `instance=10.42.58.240:8080`, `pod=cilium-d62r8`, 83 samples.
  (2) Multiplicity — **refuted**: no second pod or container carries the event (by-pod count `1`).
  (3) Counter semantics — **confirmed, and this is the answer**: it is the CRI `restartCount`
  of a pod object that survives the reboot (`kube_pod_created` = `1795105626` at 11-22T12:15Z, at
  11-26T12:15Z, and now), so it increments once per boot and never resets. (4) Six genuine
  restarts — **refuted**: `max(node_boot_time_seconds)` = `11:31:34Z`, one
  `last_terminated_timestamp` = `11:32:11Z`, one `5 → 6` step.
  **The mechanism, measured, not inferred.** `increase()` assumes a missing pre-window sample is
  `0`, so it returns the first in-window value as growth. Boundary proof at the same instant
  (first sample `11:33:57Z`): `increase[41m] = 0`, `increase[42m] = 6`, and it stays `6` at every
  evaluation from `11:35` to `12:33`, turning `0` at `12:34` — one full window. `min_over_time`,
  `max_over_time`, `first_over_time`, `last_over_time` and `last - first` all say `6,6,6,6,0`
  while `delta`/`increase` say `6` and `changes` says `1`; `changes` flips `1 → 0` at the same
  `12:33/12:34` boundary. It is also uneven across series in the identical window:
  `first`/`increase` = `6/6` (cilium-agent), `8/8` (cilium-operator), `13/0` (cilium-envoy),
  `41/0` (hubble-relay), `140/0` (longhorn-csi-plugin), `59/0` (longhorn-manager), `127/0`
  (node-driver-registrar); and the removed arm's expression `> 3` returned **exactly** the two
  fabricated series (`cilium-agent` 6, `cilium-operator` 8) on a boot with one restart each. The
  residual — *why* VM's rollup finds a previous value for cilium-envoy and not for cilium-agent —
  is an internal rollup-bookkeeping detail not determinable from the available data; it is
  recorded in the TIL as unknown, and it disqualifies the arm on its own.
  **Permanent, not "not yet".** (a) The fabricated magnitude *is* the boot count and grows by one
  per day with zero restarts, so any fixed threshold fires every morning forever; (b) it fires
  for the whole hour after boot, far past any grace (L7's page at boot+2606s was this);
  (c) it is unstable (`6` at `[42m]`, `0` at `[41m]`, `0` for a sibling in the same window), so no
  test can pin production behaviour; (d) the honest instruments (`last-first`, `min`/`max`) are
  precisely the ones a rate rule cannot use, and `last_terminated_timestamp` is a gauge that
  saturates at one event per period. The surviving arm is safe for the opposite reason —
  `CrashLoopBackOff` is an **absolute state**, not a derived rate, so a large counter cannot
  manufacture it.
  **No rule change.** `datapath-container-health-rule.yaml` is untouched: the answer does not
  prove a rate arm safe, it proves one unsafe. The only edit outside the TIL is this log entry
  plus the TIL index bullet (`docs/til/README.md`).
