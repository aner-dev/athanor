# Postmortem: 2026-11-23 ROMM restore drill and platform cascade

Status: Accepted evidence, no open action for the original blockers. Date: 2026-11-23.
Scope: `athanor` single-node cluster, literature-stack PR chain, and the agent harness that executed it.

## Executive summary

The ROMM restore drill started as a backup-verification gate for the games-leg retirement lane. It was blocked by a cascade: the only cluster node was cordoned, which took CoreDNS and the Longhorn instance-manager down after a reboot; without DNS the CSI plugin never registered, so PVC mounts failed cluster-wide. After that was repaired, the drill exposed a second independent blocker: Longhorn backup uploads from the instance-manager to RustFS were denied by a Cilium ingress rule that required a pod label the dynamically created instance-manager does not carry. A third blocker appeared at restore time: Longhorn's `storageScheduled` window was closed by retained PVs, and the drill script waited for `WaitForFirstConsumer` PVCs before creating their first consumer.

All three were fixed and verified. The final retry produced a metadata-only PASS: both `longhorn-bak` snapshots and both local drill snapshots reached `readyToUse=true`, restored PVCs reached `Bound`, reader pods reached `Ready`, and the DB marker was present. The protected `20261122` snapshots and the original Romm PVCs were never modified.

## Impact

- Cluster-wide: DNS resolution, CSI volume attachment and PVC mounting were degraded for roughly 37 minutes before repair; many workloads showed `FailedMount` or `Unknown`.
- Literature lane: Chaptarr live W3 could proceed; W7/W8/W9 stayed `NOT RUN` because the operator has no corpus yet.
- ROMM retirement: restore proof was delayed from the first drill to three retries; no data was lost and no original volume was touched.
- Delivery: eight PRs landed in one day (820, 821, 822, 827, 829, 831, 834, 839) plus one credential attempt that was deliberately refused without side effects.

## Timeline (UTC)

| Time | Event |
| ---- | ----- |
| 2026-11-22 22:48 | Node `athanor-node-01` was cordoned. No maintenance reason was recorded in cluster data; it was not a drain. |
| 2026-11-23 11:47 | Node reboot killed the Longhorn instance-manager container (`restartPolicy: Never`). The cordon kept its CR `NodeReady=False`, so no replacement was created. |
| 11:48 | CoreDNS pod became Pending because the only node was unschedulable. CSI plugin could not resolve `longhorn-backend`; `/csi/csi.sock` never came up. |
| 12:21 | First ROMM drill created `romm-data-bak-20261122` and `romm-db-data-bak-20261122`; both stayed `readyToUse=false`. Webhook errors then S3 timeouts were recorded. |
| ~12:30 | Cluster cordon removed; CoreDNS returned 1/1. Stuck instance-manager pod deleted and recreated by its CR; stuck `csi-snapshotter` pod deleted and recreated. CSI plugin reached 3/3. |
| 12:44 | Retry1 with fresh names failed at the same S3 upload point. |
| 13:05–13:15 | Hubble proved RustFS ingress was `Policy denied`. First selector attempt used `longhorn.io/component`, which is not in the Cilium identity allowlist and could never match. Corrected selector used the identity-visible namespace name `longhorn-system`; probe returned 403 and Hubble showed `FORWARDED`. |
| 13:10 | Retry2 failed during the still-unmerged policy window; DB backup nevertheless became ready. |
| 13:26 | Retry3 created all four snapshots; all reached `readyToUse=true` within seconds after policy was durable. |
| 13:37–14:07 | Restore PVCs stayed Pending because `longhorn-strict-local` uses `WaitForFirstConsumer`. Readers were created first; PVCs bound. Eight orphan `Released` PVs and their Longhorn volumes were deleted after explicit authorization to free `storageScheduled`. |
| 14:07 | Readers Ready; metadata verification completed. `0:568` ownership entries were accepted as advisory under the robust rule. Drill verdict: metadata-only PASS. |
| Later | PRs 829, 831, 834 and 839 merged; evidence and durable script fixes reached `main`. |

## Root causes

1. **Single-node cordon without a recorded owner or expiry.** `spec.unschedulable=true` on the only schedulable node made CoreDNS Pending and prevented Longhorn from replacing a dead instance-manager. This was the platform-wide trigger, not a ROMM issue.
2. **Instance-manager lifecycle gap on reboot.** The instance-manager container has `restartPolicy: Never`; a reboot kills it. Recovery depends on the CR seeing `NodeReady=True`, which the cordon prevented. No watchdog or alert covered that combination.
3. **Cilium identity allowlist mismatch.** The RustFS S3 ingress rule required `athanor.io/requires-s3=true` on the pod. Longhorn's dynamically created instance-manager has no such label, and the chart has no `podLabels` value for it. `longhorn.io/component` exists on the pod but is not admitted into Cilium identities by `cilium-config`, so that first corrective selector also failed. The identity-visible namespace name was the narrowest selector that matched.
4. **Longhorn scheduling pressure.** `storageScheduled` remained around 769 GiB while the filesystem had 244 GiB free. Retained `Released` PVs with no live claim kept replicas scheduled; a 5 GiB restore replica could not be created until eight orphan volumes were removed.
5. **Drill script sequencing.** `longhorn-strict-local` uses `WaitForFirstConsumer`; the script waited for PVC `Bound` before creating the reader pod, which is a deadlock.
6. **Over-strict ownership assertion.** The script required exactly `568:568`; legacy `0:568` entries under `fsGroup=568` are valid group-owned content. The robust rule now requires gid 568 and uid in `{0,568}`, logging uid 0 as advisory.
7. **Verification provenance gaps.** PR bodies and tracker counts drifted as `main` moved; helper verifiers sometimes ran zero probes in linked worktrees; one verifier admission was refused because no `Risk: item N` line was present; `gt` HTTPS auth expired mid-turn while SSH push still worked.

## Actions taken

- Removed the cluster cordon; restored CoreDNS, Longhorn instance-manager, CSI plugin and sidecars.
- Repaired the ROMM restore path: webhook endpoints, RustFS S3 egress via CCNP, storage-scheduled headroom, and reader-first drill sequencing.
- Landed PR #820/#821/#822 (literature, proxy scope, gost v3), #827 (Chaptarr live W3 evidence), #829 (Vaultwarden ExternalAuth restore), #831 (Jellyfin seed quote fix), #834 (Longhorn S3 ingress), #839 (ROMM postmortem evidence and drill hardening).
- Preserved all protected objects: original Romm PVCs stayed Bound on their original UUIDs; the four `20261122` `longhorn-bak` snapshots were never deleted; all six retry3 `-drill-` objects were cleaned up after verification.
- Added durable key-safe API guidance to the Chaptarr skill after discovering the live image has no `curl` and `wget --header` would expose the key in argv.

## Observability gap

- **No cordon alert.** The node could be unschedulable for hours with no signal naming it as the cause of DNS/CSI/PVC failures.
- **CSI registration was inferred from symptoms.** `FailedMount` and `driver.longhorn.io not found` appeared in many workloads, but no single check tied them to the missing instance-manager and CoreDNS dependency.
- **S3 health was checked from the wrong vantage point.** TCP from the host and RustFS pod readiness looked green while the actual Longhorn engine path was policy-denied. Hubble was needed to separate `EGRESS ALLOWED` from `INGRESS DENIED`.
- **Cilium identity allowlist was invisible during authoring.** A selector on a real pod label looked correct until endpoint identity inspection showed the label was absent.
- **Storage scheduling was hidden behind "insufficient storage".** The useful numbers (`storageAvailable`, `storageReserved`, `storageScheduled`, floor percentage) were only visible in the Longhorn Node CR and settings, not in the PVC event.
- **Harness provenance drifted.** PR bodies had stale counts and assertion numbers; helper verifiers sometimes produced no probes; a monitor printed auth lines but no status when credentials expired.

## Declared unknowns

- Who cordoned the node and why. Cluster data records the time and actor class but no reason annotation; shell history/audit was not consulted.
- Whether the node reboot had a second hardware/kernel cause beyond the recorded bootID transition.
- Why 21 of 29 `Released` PVs still reference live PVC names; only the eight with no live claim were deleted, and the rest were left untouched.
- Whether legacy `0:568` ownership is original Romm data or was introduced by an earlier image version. The operator did not authorize mounting the source PVCs for comparison, so it remains a declared unknown, not a proven fact.
- Whether the personal-site Forgejo pull credential was revoked during the outage; the mint attempt failed with 403 before any value was read or written.
- Whether the x402 image digest exists under the TLS registry path; anonymous manifest access returned 401 and no credential was used.

## Follow-up doctrine already applied

- Verify network policy from the actual consumer path with Hubble, not from host TCP probes.
- Check Cilium endpoint identity labels before choosing a selector.
- Treat single-node cordon as a tier-1 incident condition; always remove it or annotate an expiry.
- On Longhorn `insufficient storage`, read `storageScheduled` and the frozen per-disk `storageReserved` before deleting anything.
- For `WaitForFirstConsumer` storage classes, create the first consumer before waiting for PVC Bound.
- For ODD verification, include `Risk: item N` when independent review is required, and re-check helper output for actual probes.
