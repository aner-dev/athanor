# Postmortem: 2026-11-26 — the cordon, not the reboot

Status: evidence accepted; **second correction** to this document. Date: 2026-11-26.
Scope: `athanor` single-node cluster, the boot path, and the safeoff rail whose cordon was the
cause and not merely an aggravating factor.

**Correction notice, v3.** Version 1 blamed an unidentified process for killing the Cilium agent
(refuted: the node reboots daily). Version 2 concluded the chain was a *daily boot race* — the CSI
plugin giving up on DNS 6 seconds into a reboot — and recommended re-architecting DNS. **That is
also wrong.** Measured control cases show the outage only happens on boots where the node comes up
**cordoned**, and that the CSI plugin was waiting out a **30-minute DNS blackout**, not a
six-second one. The cordon was the cause. It is fixed (PR #996). No DNS work is warranted.

## 1. Summary for the reader with 60 seconds

`safe-poweroff.sh --drain` cordons the node before powering it off. `unschedulable` lives on the
node object, so it **survives the reboot** the shutdown was preparing for. The machine comes back
with nothing schedulable: on 2026-11-26 that meant **52 pods Pending at the peak**, including
**CoreDNS**, which sat `Pending` from 11:35 to 12:06. With no DNS answer, `longhorn-csi-plugin`
exited fatally after its 5 one-second retries, crash-looped on backoff, and every PVC mount in the
cluster failed. It recovered at 12:09, four minutes after the node was uncordoned.

The reboot itself is survivable. On 2026-11-24, booted **without** a cordon, the CSI plugin was
ready 6 minutes after the node came up and nothing failed.

## 2. Impact

- Cluster-wide: DNS, CSI registration and PVC mounting unavailable for ~30 minutes on 11-26 and
  ~40 minutes on 11-25; 52 pods Pending at peak.
- Restarts over 7 days, per container: `longhorn-csi-plugin` 58, `node-driver-registrar` 59,
  `longhorn-manager` 45, `hubble-relay` 66, `cilium-operator` 14, `cilium-agent` 9,
  `cilium-envoy` 9, `longhorn-liveness-probe` 9.
- No data loss. No volume degraded or faulted (35 healthy, 38 detached, 0 degraded, 0 faulted).
- Diagnosis cost: three successive wrong root causes, and one wrong remediation recommended to the
  operator (node-local DNS) that would have built a workload to fix a cordon.

## 3. The decisive measurement

Three consecutive daily boots, same node, same procedure, one variable:

| Boot | Node cordoned | CoreDNS ready | `longhorn-csi-plugin` ready | Outcome |
| --- | --- | --- | --- | --- |
| 2026-11-26 | **yes**, 11:35 → 12:05 | 12:06 | 12:09 | cluster-wide mount failure |
| 2026-11-25 | **yes**, 11:38 → 12:16 | 12:16 | 12:18 | cluster-wide mount failure |
| 2026-11-24 | no (`unschedulable = 0` throughout) | — | 11:34 (6 min after boot) | nothing failed |

`kube_node_spec_unschedulable = 1` for exactly the window in which `kube_pod_status_phase{pod="coredns…",phase="Pending"} = 1`, and the CSI plugin became ready minutes after the node was uncordoned. The correlation is one-to-one on both failure days and absent on the control day.

## 4. Timeline, 2026-11-26 (UTC)

| Time | Event |
| --- | --- |
| 11:32:43 | Node boots (`node_boot_time_seconds` jumps) |
| 11:33:21 | ~40 containers across every namespace terminate together: the daily shutdown |
| 11:33:57 | CoreDNS pod created → **cannot be scheduled** |
| 11:35 | `kube_node_spec_unschedulable = 1`. Pending pods begin to accumulate; peak **52** |
| 11:35–12:05 | CoreDNS `Pending`. Every DNS lookup in the cluster has no answer |
| 11:42–11:48 | `longhorn-backend` endpoint count flaps 1→0→1→0 as its own pods churn |
| 12:03:34 | `longhorn-csi-plugin`: `lookup longhorn-backend on 10.43.0.10:53: … connection refused` ×5, then `level=fatal` → exit 1 |
| 12:05 | Node uncordoned. Scheduling resumes |
| 12:06 | CoreDNS ready |
| 12:09 | `longhorn-csi-plugin` ready. Mounts recover |

## 5. Hypotheses, in the order they were held

| # | Hypothesis | Verdict |
| --- | --- | --- |
| 1 | Longhorn storage fault | **Refuted.** Disk schedulable, 275.8 GB free, 0 unhealthy volumes |
| 2 | CPU request saturation (11850m / 98% of allocatable) | **Real, not causal.** Fixed the same day to 8250m; unrelated |
| 3 | An unidentified process kills the Cilium agent | **Refuted.** 8 restarts = 8 boots, 1 per boot, 0/h between boots |
| 4 | CoreDNS misconfiguration / too few replicas | **Refuted as the cause.** One replica is a fragility, but the pod was `Pending`, not crash-looping — a second replica would have been `Pending` too |
| 5 | A daily boot race: CSI impatience on DNS | **Refuted as the cause.** It is an *amplifier*. The DNS gap was 30 minutes, not 6 seconds |
| 6 | The node comes up cordoned; nothing schedules; CoreDNS is Pending; DNS has no answer | **Confirmed**, with a control case |

## 6. Root cause

**One defect, in one script.** `safe-poweroff.sh --drain` cordons the node, which on a single node
protects nothing (there is nowhere to migrate to — the script already skipped *eviction* for exactly
that reason) and whose only durable effect is `unschedulable=true`, which survives the reboot.

**Two amplifiers, neither of which is worth a workstream of its own:**

1. `longhorn-csi-plugin` resolves its backend once at startup and treats failure as fatal after
   ~5 seconds. On a healthy boot it wins the race anyway (11-24: ready in 6 minutes). On a
   cordoned boot it loses 30 minutes in a row.
2. CoreDNS runs as a single replica with `maxUnavailable: 1` and no PDB. On a schedulable node that
   costs seconds. It is not what broke this, and adding replicas would not have helped, because the
   failure was scheduling, not capacity.

## 7. Why it recurred

Because the cordon was the default of the rail used every evening, and the failure resolved as soon
as somebody noticed and uncordoned. Two consecutive days show the same signature; 2026-11-23
documented it in prose ("the only cluster node was cordoned, which took CoreDNS and the Longhorn
instance-manager down after a reboot") without the cordon ever leaving the script.

## 8. Fixed

- **The cordon** (PR #996): a single-node cluster is no longer cordoned unless `--cordon` is passed
  explicitly; the skip is explained instead of printing an uncordon reminder nobody reads.
  `tests/scripts/test-safeoff-single-node-cordon.sh` pins it, RED before and GREEN after.
  **This is the fix.** Everything below is defence in depth.
- **Alerting** (PR #1007): `DatapathContainerCrashLooping` and `DatapathContainerRestartingRepeatedly`
  over the Cilium and Longhorn planes, thresholded on the measured cadence (0 restarts/hour outside
  the boot window; CLBO sustained 10m). Verified live: the `VMRule` is `operational`, vmalert has the
  group loaded with both rules, and nothing is firing. It would have named this failure on day one.

## 9. Not done, deliberately

1. **Node-local DNS: not needed.** It was the recommendation of version 2 of this document and it is
   withdrawn. It would only remove DNS from the service-map path, while the actual blackout came
   from CoreDNS being *unschedulable*. It would have added a workload, a CNP and a host-level k3s
   flag to fix a problem that no longer exists.
2. **CSI patience (optional, low priority).** An initContainer or retry that waits for
   `longhorn-backend` to resolve and answer would convert a fatal 5-second timeout into a bounded
   wait. Worth doing one day as belt-and-braces; not worth a lane now. It changes no outcome on
   11-24 and only shortens the crash-loop window on a hypothetical future scheduling incident.
3. **More CoreDNS replicas: no.** The rejection above stands: the pod was `Pending`, not overloaded.
4. **The daily poweroff: keep it.** The reboot is survivable — proven by 11-24 — and it is no longer
   accompanied by a cordon. The measured cost of a normal boot is a few minutes of Convergence, not
   an outage.

## 10. Lessons that generalize

- **A control case is worth more than three hypotheses.** The 11-24 boot, run without the variable
  under suspicion, took 30 seconds to overturn a root cause that had already been written into a
  merged document and turned into a workstream recommendation.
- **"The reboot kills everything" is not the same as "the reboot breaks everything".** The mass
  termination was real and irrelevant: the cluster recovers from it on its own. What did not recover
  was the scheduling decision made the night before.
- **Ask what is missing from the picture, not just what is present.** `Pending` was the answer for
  three days and nobody looked at `kube_node_spec_unschedulable`; the whole investigation chased the
  containers that *were* running.
- **A symptom that amplifies a cause can be mistaken for the cause forever if nobody measures the
  size of the window.** The CSI plugin's 5-second patience was decisive only in the presence of a
  30-minute blackout. Fixing the amplifier would have felt like progress and changed nothing.
- **Correct the document, even twice.** A merged postmortem that recommends the wrong remediation is
  worse than no postmortem: it spends somebody's week.
