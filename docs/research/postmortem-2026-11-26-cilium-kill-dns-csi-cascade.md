# Postmortem: 2026-11-26 — Cilium agent kill → DNS outage → CSI cascade

Status: evidence accepted; one defect fixed, two open. Date: 2026-11-26.
Scope: `athanor` single-node cluster, `media` namespace as the visible victim, and the
safeoff rail whose cordon trap this incident made unavoidable to fix.

**This is the third occurrence of one failure chain.** `2026-11-17` (Komga stall) and
`2026-11-23` (ROMM restore drill) recorded it before. The 11-23 postmortem named the
cordon as the trigger and the chain as the cause, and the cordon trap stayed in the
script for three more days. What was documentation was treated as a fix.

## 1. Summary for the reader with 60 seconds

At `2026-11-26T11:33:21Z` the Cilium agent on the only node terminated (`exit 255`,
8th restart). While it came back up, the eBPF service map was absent, so **every
Service ClusterIP was unreachable** — including `kube-dns` at `10.43.0.10`. The
Longhorn CSI plugin resolves `longhorn-backend` at startup and treats a DNS failure
as **fatal after ~6 seconds**, so it exited and crash-looped. With the plugin dead,
the CSI driver was not registered, and **every PVC mount in the cluster failed**.

The user-visible symptom was a `media` namespace where ~20 workloads sat in
`PodInitializing` and `prowlarr` could not schedule. The first diagnosis of the
session — CPU request saturation — was **real but concurrent**, not causal.

## 2. Impact

- Cluster-wide: DNS, CSI registration and PVC mounting unavailable. `media`, `ente`,
  `forgejo`, `miniflux`, `grafana`, `headscale`, `openbao` all blocked.
- `longhorn-csi-plugin`: 163 restarts; `node-driver-registrar`: 150;
  `longhorn-liveness-probe`: 91; `longhorn-manager`: 76.
- No data loss. No volume was left degraded or faulted (verified after the repair:
  35 healthy, 38 detached, 0 degraded, 0 faulted).
- Diagnosis time dominated by a wrong-but-plausible first hypothesis (CPU requests,
  which were genuinely at 98% of allocatable while using 21%).

## 3. Timeline (UTC, as observed)

| Time | Event |
| --- | --- |
| 11:33:21 | `cilium-d62r8` container terminated, `exit 255`, `lastState.reason=Unknown`; restart 8 |
| 11:33:29 | Longhorn daily-snapshot CronJobs start spawning (unrelated schedule, same window) |
| 11:33:38 | Cilium agent back up |
| 11:33:57 | CoreDNS pod recreated |
| 12:03:34–12:03:39 | `longhorn-csi-plugin` logs `lookup longhorn-backend on 10.43.0.10:53: read udp …: read: connection refused`, retries every 1s, then `level=fatal` → exit 1 |
| 12:05:00–12:05:30 | `node-driver-registrar` never connects to `/csi/csi.sock` → `context deadline exceeded` → exit 1 |
| 12:04–12:06 | Second churn wave: `snapshot-controller`, `blocky`, `instance-manager`, `soularr`, `media` pods recreated |
| 13:37 | Baseline captured for the CPU work: node at 11850m requests (98%), `prowlarr` still `ContainerCreating` |
| 13:41–13:44 | CPU right-sizing reconciled; `prowlarr` reached Running |

## 4. Measurements (command → reading)

```
kubectl -n longhorn-system logs longhorn-csi-plugin-lb2sj -c longhorn-csi-plugin --previous
  → "lookup longhorn-backend on 10.43.0.10:53: … read: connection refused" ×5
  → level=fatal msg="Error starting CSI manager: Failed to initialize Longhorn API client"
```

```
kubectl -n kube-system get pod cilium-d62r8 -o json
  → restarts=8, lastState.terminated: reason=Unknown, exitCode=255, finishedAt=11:33:21Z
kubectl -n kube-system get pods | restarts: cilium 8, cilium-envoy 15, operator 10, hubble-relay 65
```

```
kubectl -n kube-system get deploy coredns -o jsonpath='{.spec.replicas}{.spec.strategy}'
  → replicas=1  RollingUpdate  maxUnavailable=1     (no PDB in kube-system except hubble-relay)
```

```
kubectl get node athanor-node-01   (both during and after)
  → Ready=True, MemoryPressure=False, DiskPressure=False, PIDPressure=False
  → bootID unchanged since 2026-11-18 → this was NOT a reboot
```

```
kubectl describe node athanor-node-01 → cpu requests 11850m (98%) / 60700m limits, usage 2639m
  → a real, concurrent defect; fixed the same day to 8250m (68.75%)
```

## 5. Hypotheses, in the order they were held

| # | Hypothesis | Verdict |
| --- | --- | --- |
| 1 | Longhorn storage fault (404 restarts) | **Refuted.** Longhorn healthy: disk schedulable, 275.8 GB available, 0 unhealthy volumes. The restarts were a *symptom* |
| 2 | CPU request saturation blocked the pods | **Partially true, not causal.** Requests were at 98% of allocatable for 21% of real usage — a genuine defect, fixed, but `prowlarr` never blocked the CSI plugin |
| 3 | Node reboot / storage detach failure | **Refuted.** `bootID` unchanged since 2026-11-18; kubelet never restarted |
| 4 | CoreDNS misconfiguration or too few replicas | **Refuted as the cause.** One replica is a real fragility, but the ClusterIP was unreachable *because the service map was gone*, not because the endpoint list was empty |
| 5 | Cilium agent termination → no service map → DNS refused → CSI fatal | **Confirmed.** Every observed message follows from it |

## 6. Root cause, in two layers

**Trigger.** The Cilium agent is killed on this node repeatedly (8 restarts, plus 15 on
`cilium-envoy` and 65 on `hubble-relay`). Why it is killed is **not known** — its
previous instance logged nothing between 2026-11-25 22:43 and its termination at
11:33:21, so the kill is invisible in application logs. That question is open.

**Structural fragility (the reason a routine agent restart becomes a cluster outage).**

1. DNS is reached through a **Service ClusterIP**, which depends on the same datapath
   the agent rebuilds. Removing DNS from that path is the fix, and adding replicas is not.
2. `longhorn-csi-plugin` treats DNS failure as **fatal at startup** (6s of retries, then
   exit). Any workload with that behaviour converts a sub-second DNS gap into a
   crash-loop that outlasts the gap.
3. On a single node with `maxUnavailable: 1` and no PDB, a CoreDNS replacement has no
   floor to stand on.

## 7. Why it recurred

The 2026-11-23 postmortem states: *"the only cluster node was cordoned, which took
CoreDNS and the Longhorn instance-manager down after a reboot; without DNS the CSI
plugin never registered, so PVC mounts failed cluster-wide"*, and records that the
cordon had no maintenance reason in cluster data — a forgotten cordon.

The chain was written down in full. The **cordon that causes it stayed in the script**,
and `unschedulable` lives on the node object, so it survives the reboot it was meant for.
Documentation was again treated as a fix; the fourth occurrence would have been a fifth
document.

## 8. Fixed today

- **The cordon trap.** `scripts/safe-poweroff.sh` now skips the cordon on a single-node
  cluster unless `--cordon` is passed explicitly, and says why in its output instead of
  printing an uncordon reminder nobody reads. The script already skipped *eviction* on
  one node for the same reason; the cordon was the remaining half of a rule applied to
  only one of its two consequences.
- **Regression probe:** `tests/scripts/test-safeoff-single-node-cordon.sh` — offline, with
  stubbed `kubectl`/`doas`/`systemctl`, asserting four things: no cordon on one node, the
  skip is explained, no false "uncordon" debt note, and `--cordon` still works as an
  explicit opt-in. RED before the change (4 failures), GREEN after.

## 9. Not fixed, and deliberately so

1. **Why the Cilium agent is killed.** Unknown, needs node-level evidence (`journalctl -u
   k3s`, kernel log) that no agent flow has. Highest-value open item: without it the
   trigger recurs.
2. **DNS off the service map.** The correct remediation is a node-local DNS cache
   (`hostNetwork`, answering on the node address), not more CoreDNS replicas. This is a
   new workload with its own CNP and resource decisions, so it belongs in its own lane
   rather than bolted onto a postmortem.
3. **CSI plugin tolerating DNS loss.** Upstream behaviour in Longhorn; not ours to patch.
4. **`cilium-dbg`/agent restart hygiene** (8/15/65 restarts across the Cilium plane) —
   a separate investigation.

## 10. Lessons that generalize

- A symptom that is real can still be the wrong symptom. CPU at 98% of allocatable was
  true and fixable and had nothing to do with the outage; the first hour went there.
- **A dismissed hypothesis needs a written reason, not a silence.** "Longhorn looks
  healthy" was true; "so the restarts are a symptom of something else" was the step that
  broke the case open, and it took a restart-reason dump to reach it.
- **When a postmortem names a defect, either fix it or file it.** The 11-23 document
  named the cordon; three days later the same chain fired.
- Alerts that only watch the *victim* (pods stuck) will always tell you about the last
  link of the chain. The link that matters here — a `terminated` with `exit 255` on the
  datapath agent — produced no alert at all.
