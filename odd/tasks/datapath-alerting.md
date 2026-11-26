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
