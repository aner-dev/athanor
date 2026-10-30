# TIL: Cilium L2 Announcer Silent After Node Reboot

## Problem
After a node reboot (Oct 29 08:20 UTC-3), all Cilium L2-announced VIPs (`.240`, `.241`, `.242`, `.243`) stopped responding to ARP requests from LAN clients. The VIPs were dark for ~40 minutes until a manual workaround (`ip addr add .../32 dev eth0`) was applied.

All control-plane indicators were green:
- Leases held and renewing every ~10s
- Services programmed in BPF (`cilium-dbg service list` showed active frontends)
- Local `curl` to VIPs worked (BPF host-routing bypasses ARP)
- `cilium-dbg status` all-OK
- No errors in agent/operator logs

Only symptom: **ARP requests from remote LAN hosts went unanswered**.

## Root Cause
**Boot-order race condition between agent startup and BPF L2 responder liveness check.**

### Mechanism
1. Cilium 1.20.3's BPF L2 responder (`handle_l2_announcement` in `bpf/lib/l2_responder.h`) checks `RUNTIME_CONFIG_AGENT_LIVENESS` (index 1 in `cilium_runtime_config` map)
2. If `ktime_get_ns() - agent_liveness > L2AnnouncementsMaxLiveness`, the responder returns `CTX_ACT_OK` (silently drops ARP)
3. `L2AnnouncementsMaxLiveness` is set from `L2AnnouncerLeaseDuration` in `pkg/datapath/config/host.go:Netdev()`:
   ```go
   cfg.L2AnnouncementsMaxLiveness = uint64(option.Config.L2AnnouncerLeaseDuration.Nanoseconds())
   ```
4. Default `L2AnnouncerLeaseDuration` = **15 seconds** (from `l2announcements.leaseDuration` Helm default)
5. On cold boot (Artix + k3s + Longhorn volumes + Cilium agent), agent startup can exceed 15s
6. During this window, the BPF responder sees stale/zero liveness and stops answering ARP
7. Once agent starts, it writes liveness every 1s, but the lease may have already expired and leadership lost

### Evidence
- Lease for external-gateway created at 12:00:42Z, holder `athanor-node-01`
- Agent pod started ~12:00:42Z (25m ago at check time)
- `cilium_l2_responder_v4` map has entries for all 4 VIPs on ifindex 2 (eth0)
- But no ARP responses emitted (confirmed via `cilium-dbg monitor --type drop` - no drops, just silence)
- Workaround of adding `/32` IPs to `eth0` makes kernel answer ARP, confirming datapath works

## Fix Applied

### 1. Increase Lease Duration (HelmRelease)
**File**: `infrastructure/controllers/core/networking/cilium/base/helm-release.yaml`

```yaml
l2announcements:
  enabled: true
  leaseDuration: 5m          # Was: default 15s
  leaseRenewDeadline: 30s    # Was: default 5s
  leaseRetryPeriod: 10s      # Was: default 2s
```

**Rationale**: 5-minute lease gives ample time for cold boot (Longhorn volume mounts, k3s init, Cilium agent startup, BPF map population). The agent updates liveness every 1s, so leadership is maintained once acquired.

### 2. Synthetic ARP Watchdog (CronJob)
**Files**: 
- `infrastructure/controllers/core/networking/cilium/base/arp-watchdog.sh` - Watchdog script (moved next to its CronJob in review; see appendix)
- `infrastructure/controllers/core/networking/cilium/base/arp-watchdog-cronjob.yaml` - K8s CronJob

Runs every 5 minutes from a pod with `hostNetwork: true`, uses `arping` to test each VIP from the LAN segment, alerts via ntfy on failure.

### 3. Workaround Retirement
The manual `ip addr add .../32 dev eth0` workaround is no longer needed and should be removed. It caused a side effect: pod-bound UDP replies for LAN clients could get swallowed by the local stack (phone DNS to `.242:53` flapped; TCP unaffected).

## Verification Plan

### Pre-merge (k3d-local-dev)
1. Apply manifests to k3d test cluster
2. Verify `l2announcements.leaseDuration=5m` appears in cilium-config ConfigMap
3. Simulate node reboot (delete agent pod, wait for recreation)
4. From separate container in same network, `arping -c 3 <VIP>` should succeed within 30s

### Post-merge (Production)
1. Coordinate announced reboot with operator
2. After reboot, verify from two LAN hosts (wired + wifi):
   ```bash
   arping -c 3 -I eth0 192.168.100.240
   arping -c 3 -I eth0 192.168.100.241
   arping -c 3 -I eth0 192.168.100.242
   arping -c 3 -I eth0 192.168.100.243
   ```
3. All should respond within 5 minutes with ZERO manual commands
4. Confirm ntfy alert does NOT fire (watchdog stays green)

## Key Files Changed
- `infrastructure/controllers/core/networking/cilium/base/helm-release.yaml` - Lease duration increase
- `infrastructure/controllers/core/networking/cilium/base/arp-watchdog-cronjob.yaml` - Watchdog CronJob
- `infrastructure/controllers/core/networking/cilium/base/kustomization.yaml` - Added CronJob to build

## References
- Cilium source: `pkg/datapath/config/host.go` (Netdev function)
- Cilium source: `bpf/lib/l2_responder.h` (handle_l2_announcement)
- Cilium source: `pkg/l2announcer/l2announcer.go` (leaseTimings)
- Issue: cilium/cilium#38223 (similar symptoms after kernel upgrade)
- Issue: cilium/cilium#40735 (L2 announcements stop after control-plane shutdown)

## Recurrence Prevention
The 5m lease duration provides ~20x headroom over typical cold boot time. If boot ever exceeds 5m, the watchdog will alert immediately instead of being discovered via dead phone app.

## Appendix: Post-Review Hardening (2026-10-29)

The initial slice of this fix was reviewed before merge and reworked. Diagnosis above
stands unchanged; what changed is implementation quality:

- **No static VIP list.** Gateway LB IPs are pool-assigned (`.240-.254`); only `.242`
  (blocky) and `.243` (forgejo-ssh) are pinned via annotations. A hardcoded list rots
  into false positives. The script now discovers VIPs at runtime from the K8s API
  (Services with `athanor.io/l2-announced=true` UNION Gateway `status.addresses`).
- **Single source for the script.** It travels with its CronJob via `configMapGenerator`
  (`disableNameSuffixHash`); the former `scripts/` copy was removed.
- **Fail-loud everywhere.** `curl --fail` on the ntfy push, exit 2 when discovery is
  impossible or the toolset is incomplete — a scheduled run that checks nothing, or
  pushes nowhere, is a failure, never a green.
- **Alert-path honesty.** The push leg (pod -> ClusterIP `ntfy.ntfy.svc`) survives an
  L2 outage, but phone delivery rides the Gateway VIPs: during a total outage the
  human notification waits for recovery. The red Job history is the durable signal
  meanwhile; partial-outage alerts are unaffected. Future upgrade: provision an
  `NTFY_TOKEN` (script already supports it as Bearer auth) instead of relying on
  anonymous publish being ACL-allowed.
- **House-conformant CronJob.** No resource labels (ADR-045), digest-pinned
  `netshoot` image (verified to ship iputils `arping` + `curl` + `jq`), `volumeMounts`
  for the script and an `emptyDir` `/tmp` under `readOnlyRootFilesystem`, read-only
  ClusterRole (list services/gateways) for discovery, house timeout/history values.