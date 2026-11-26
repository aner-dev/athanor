# Postmortem: 2026-11-26 — daily reboot → DNS window → CSI cascade

Status: evidence accepted; the trigger is now identified and it **corrects the first version of
this document**. Date: 2026-11-26.
Scope: `athanor` single-node cluster, the boot path, and the safeoff rail whose cordon made a
routine reboot into an outage.

**Correction notice.** The first version of this postmortem (PR #996, same day) concluded that
the Cilium agent was "killed" by an unidentified process and that the node had not rebooted.
Both statements are wrong. Metrics taken later the same day show **eight boots in seven days**
and ~40 containers across every namespace sharing one `last_terminated_timestamp`. The trigger is
the documented daily shutdown, performed by design. What follows replaces that section; the
measurements and the corrected root cause are at §4–§6.

**This is the third occurrence of one chain.** `2026-11-17` (Komga stall) and `2026-11-23` (ROMM
restore drill) recorded it before. The 11-23 postmortem named the cordon as the trigger and the
chain as the cause; the cordon trap stayed in the script for three more days.

## 1. Summary for the reader with 60 seconds

The cluster is powered off and on **once a day**, by procedure. Every boot kills ~40 containers
at once (`reason=Unknown`, `exitCode=255` — the CRI signature of a node shutdown), and they all
start again simultaneously, including `cilium-agent`, CoreDNS and `longhorn-csi-plugin`.

In that first minute the eBPF service map is being rebuilt, so the `kube-dns` **ClusterIP** is
unreachable. `longhorn-csi-plugin` resolves `longhorn-backend` at startup and treats a DNS failure
as **fatal after ~6 seconds**. It exits, crash-loops, and with the plugin dead the CSI driver is
never registered — so **every PVC mount in the cluster fails**. Measured on the last boot: 9
restarts for that one container inside the boot hour, and a continuous `CrashLoopBackOff` of
**70 minutes** on 2026-11-22.

On 2026-11-26 a cordon left over from the previous shutdown was still on the node, so the
crash-looping pods had nowhere to be rescheduled while k3s recovered. That is what turned a bad
morning into a visible outage.

## 2. Impact

- Cluster-wide: DNS resolution, CSI registration and PVC mounting unavailable for ~30 minutes on
  11-26; longer on the worse days.
- Restarts over 7 days, per container: `longhorn-csi-plugin` 58, `node-driver-registrar` 59,
  `longhorn-manager` 45, `hubble-relay` 66, `cilium-operator` 14, `cilium-agent` 9,
  `cilium-envoy` 9, `longhorn-liveness-probe` 9.
- No data loss. No volume degraded or faulted (verified after the repair: 35 healthy, 38
  detached, 0 degraded, 0 faulted).
- Diagnosis cost: the first hypothesis of the session (CPU requests at 98% of allocatable) was
  real but unrelated, and the first version of this document blamed a phantom process kill.

## 3. Timeline (UTC)

| Time | Event |
| --- | --- |
| 2026-11-25T11:30:11Z | Node boot (routine, as every day) |
| 2026-11-25T11:36:30Z | `cilium-agent` container starts; logs normally until 22:43, then nothing — the overnight node is idle, not hung |
| 2026-11-26T11:32:43Z | **Node boot.** `node_boot_time_seconds` jumps to `1795692763` |
| 2026-11-26T11:33:21Z | ~40 containers across `flux-system` (8), `kube-system` (8), `cert-manager` (5), `victoriametrics` (5), `longhorn-system` (4) and every app namespace terminate together: daily shutdown |
| 11:33:29 | Longhorn daily-snapshot CronJobs start spawning in the same window |
| 11:33:57 | CoreDNS pod recreated |
| 11:40–12:10 | Boot storm: `longhorn-csi-plugin` restarts 5, then 2, 2, 1 (9 total); `longhorn-manager` 3/3/2; `node-driver-registrar` 5/3/1/2 |
| 12:03:34 | `longhorn-csi-plugin` logs `lookup longhorn-backend on 10.43.0.10:53: … read: connection refused`, retries 1s apart, then `level=fatal` → exit 1 |
| 12:05 | `node-driver-registrar` never connects to `/csi/csi.sock` → `context deadline exceeded` |
| 13:37 | Baseline captured: node at 11850m CPU requests (98%), `prowlarr` still `ContainerCreating` |
| 13:41–13:44 | CPU right-sizing reconciles; `prowlarr` reaches Running |

## 4. Measurements

```
node_boot_time_seconds over 7d (changes only)  → 8 boots, one per day, 08:10–10:09 local
  2026-11-20 08:18, 11-20 10:09, 11-21 08:53, 11-22 08:31, 11-23 08:46,
  11-24 08:31, 11-25 08:30, 11-26 08:32  (local, -03)
uptime between the last two boots: 24h02m
```

```
last_terminated_timestamp == 1795692801 (2026-11-26T11:33:21Z), count by namespace:
  flux-system 8 | kube-system 8 | cert-manager 5 | victoriametrics 5 | longhorn-system 4
  media 1 | rustfs 1 | blocky 1 | miniflux 1 | ntfy 1 | openbao 1 | external-secrets 1
  cnpg-system 1 | finance-hub 1 | headscale-operator 1 | kube-state-metrics 1 | node-exporter 1
  → the whole node, in the same second. Not a selective kill.
```

```
OOM refuted:
  node_memory_MemAvailable_bytes   4.7–6.3 GiB available across the day
  node_vmstat_oom_kill             no increment in 24h
  container_oom_events_total       empty for the cilium and longhorn planes
```

```
restart rate OUTSIDE the post-boot window (aggregate-then-increase, 5m steps, 7d):
  cilium-agent 0/h | cilium-envoy 0/h | hubble-relay 0/h
  longhorn-csi-plugin 0/h | longhorn-manager 0/h
  → the plane does not flap between boots. Every restart is a boot restart.
```

```
longest continuous CrashLoopBackOff (1m resolution, 7d):
  longhorn-csi-plugin 70m (ends 2026-11-22 12:50) | hubble-relay 48m | longhorn-manager 45m
  worst storm ENDS 79 minutes after boot
```

```
kubectl -n longhorn-system logs longhorn-csi-plugin-… -c longhorn-csi-plugin --previous
  → "lookup longhorn-backend on 10.43.0.10:53: read udp …: read: connection refused" ×5
  → level=fatal msg="Error starting CSI manager: Failed to initialize Longhorn API client"
```

## 5. Hypotheses, in the order they were held

| # | Hypothesis | Verdict |
| --- | --- | --- |
| 1 | Longhorn storage fault | **Refuted.** Disk schedulable, 275.8 GB available, 0 unhealthy volumes. The restarts are a symptom |
| 2 | CPU request saturation (11850m / 98% of allocatable) | **Real, not causal.** A genuine defect, fixed the same day to 8250m (68.75%), unrelated to the CSI plugin dying |
| 3 | Node reboot | **Confirmed**, and the first version of this document wrongly refuted it. `node_boot_time_seconds` moves daily |
| 4 | CoreDNS misconfiguration or too few replicas | **Refuted as the cause.** One replica is a real fragility, but the ClusterIP was unreachable because the service map was rebuilding, not because the endpoint list was empty |
| 5 | Cilium agent "killed" by an unidentified process | **Refuted.** 8 restarts = 8 boots, exactly one per boot (measured: 9 terminations in 7d for 8 boots). Nothing kills it between boots |
| 6 | Boot race: simultaneous start → service map rebuilding → DNS ClusterIP refused → CSI fatal | **Confirmed**, and it reproduces every morning |

## 6. Root cause

**Trigger (by design):** the documented daily shutdown. `scripts/safe-poweroff.sh` powers the
node off; it comes back the next morning; ~40 containers restart at once.

**Why a routine reboot becomes a cluster-wide mount failure:**

1. The CSI plugin resolves `longhorn-backend` **once, at startup**, and treats failure as fatal
   after ~6 seconds of retries. There is no ordering guarantee that
   `cilium-agent` + CoreDNS are serving before it runs, and no patience on its side.
2. DNS is reached through a **Service ClusterIP**, which depends on the very datapath that is
   being rebuilt at that moment. On a single node with `maxUnavailable: 1` and no PDB, a CoreDNS
   replacement has no floor to stand on.
3. With the plugin dead the CSI driver is not registered, and `driver.longhorn.io not found in
   the list of registered CSI drivers` is the message every workload reports — the **last** link
   of the chain, and the only one anyone notices.

**Aggravating factor on 2026-11-26:** a cordon from the previous shutdown was still on the node.
`unschedulable` lives on the node object and survives a reboot, so the crash-looping pods had
nowhere to be rescheduled while k3s recovered. Fixed in PR #996: the rail no longer cordons a
single-node cluster unless `--cordon` is passed.

## 7. Why it recurred

It is not an anomaly. It is the **normal morning**, and it has been failing in ways that often
self-heal within a few minutes — which is exactly why nobody filed it. 58 container restarts for
one CSI plugin in seven days, with a 70-minute crash-loop on its worst day, produced no alert, no
ticket and no entry in any prior postmortem except as an unexplained symptom of 11-23.

The 11-23 postmortem named the cordon and the chain; the cordon stayed in the script. This time
the chain is not left as prose: the cordon is fixed with a regression probe, and the failure of
the boot race is being wired to an alert that fires on persistent crash-looping while ignoring the
expected one restart per boot.

## 8. Fixed today

- **The cordon trap** (PR #996): single-node skips the cordon unless `--cordon`; the skip is
  explained instead of printing an uncordon reminder nobody reads.
  `tests/scripts/test-safeoff-single-node-cordon.sh` pins it — RED before (4 failures), GREEN after.
- **Alerting on the failure mode** (this lane): a rule on persistent `CrashLoopBackOff` and on
  restarts beyond the post-boot window, for `cilium-agent`, `cilium-envoy`, `cilium-operator`,
  `hubble-relay`, `longhorn-csi-plugin` and `longhorn-manager`. The threshold is derived from
  measurement, not guessed: restarts are **0/h outside the boot window** for the whole plane, and
  the worst storm ends **79 minutes** after boot.

## 9. Not fixed, and deliberately so

1. **The boot race itself.** The correct fix is to make the storage plane patient or ordered:
   either the CSI plugin waits for `cilium-agent` + CoreDNS readiness before dialing (an
   initContainer or a retry policy — upstream behaviour, not ours to patch), or DNS leaves the
   service-map path entirely (a node-local cache on a `hostNetwork` pod answering on the node
   address). The second is a new workload with its own CNP and resource decisions, so it is its
   own lane. This is the **highest-value open item**: it fires tomorrow morning.
2. **Whether the daily shutdown is still the right default.** The machine is powered off every
   day, which buys something (power, quiet) and costs a cluster-wide restart race every morning.
   That is an operator decision, not an engineering one, and it is worth revisiting with the
   numbers above in hand.
3. **CPU requests at 98% of allocatable** — fixed today, and it was never the cause.

## 10. Lessons that generalize

- **A plausible symptom is not a cause.** CPU at 98% of allocatable was real, fixable, and
  irrelevant. The first version of this document then invented a phantom agent kill.
- **Ask the metric, not the memory.** The claim "the node did not reboot, bootID unchanged since
  2026-11-18" was wrong: the node reboots **daily**. `node_boot_time_seconds` answered it in one
  query, and it took eight hours to ask. When a hypothesis rests on a remembered reading, re-read
  it before writing it into a postmortem.
- **A mass termination sharing one timestamp is infrastructure, not software.** ~40 containers in
  every namespace dying in the same second is a node event. No amount of Cilium log reading would
  have found a bug there, because there isn't one.
- **When a postmortem names a defect, either fix it or file it.** The 11-23 document named the
  cordon; three days later the same chain fired.
- **A daily failure hides better than a rare one.** It self-heals often enough to be dismissed, so
  it never earns a ticket. Restart counts over a week are the cheapest way to see it.
