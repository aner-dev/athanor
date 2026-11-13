# media-volume-recovery — restore `qbittorrent-data` and then run the Soulseek lane's post-merge acceptance

The media claim `media/qbittorrent-data` (60 GiB, `longhorn-media-retain`) is `detached`/`faulted` with zero live replicas: Longhorn reports `no data exists` when it tries to auto-salvage, and it refuses to place a new replica (`insufficient storage`). Every workload that mounts it is Pending — `qbittorrent` since before the Soulseek merge, `navidrome` for three hours, and the two new `slskd`/`soularr` pods since their HelmRelease was created. The Soulseek lane (PR #446) therefore cannot run its deferred post-merge acceptance (T3 in `odd/tasks/soulseek-lane.md`), and the block is in the storage plane, not in those manifests.

Status: Active. Date: 2026-11-13 (last Status change).

Branch `docs/odd-media-volume-recovery` from `forgejo/main` `480fa8a0`. Delivery: `ask-on-risk`. Test runner: none (the work is live-cluster state and read-only probes; no runnable unit).
Lane: live (post-merge single-writer only — the recovery mutates live Longhorn/Kubernetes state, and there is no pre-merge shape of it to validate in k3d).

## Problem

Captured read-only on 2026-11-13 from the implementation session of PR #446, immediately after that PR merged (`cbc9b1b2`) and `layer-05-apps` reconciled it. Nothing below was changed by that merge; the evidence shows the volume was already down.

**The volume.** `pvc-bf273f81-e0ec-4dde-ad67-f4e7c58152eb`, `spec.size` 60 GiB, StorageClass `longhorn-media-retain` (`numberOfReplicas "1"`, `dataLocality best-effort`, `fsType xfs`), PVC `media/qbittorrent-data` `Bound`, `RWO`, volume age 21h. Status: `state: detached`, `robustness: faulted`. Conditions:

```
Scheduled=False  ReplicaSchedulingFailure: precheck new replica failed: insufficient storage
WaitForBackingImage=False · TooManySnapshots=False · OfflineRebuilding=False · Restore=False
```

**The `longhorn-manager` logs**, repeating every 30s, `2026-11-13T18:11Z`–`18:14Z`:

```
info    All replicas are failed, set engine salvageRequested to true
info    All replicas are failed, auto-salvaging volume
warning Failed to auto salvage volume: no data exists
info    Cannot find a reusable failed replicas for volume pvc-bf273f81-…
warning Precheck failed for creating new replica pvc-bf273f81-…-r-<id>: insufficient storage:
        disk default-disk-ad192bd47d0036e8 on node athanor-node-01 does not have enough storage
        available for replica pvc-bf273f81-… with size 64424509440
```

**The puzzle the next session must close.** The disk entry reports `storageAvailable 313Gi`, `storageMaximum 809Gi`, `storageScheduled 535Gi`, with `storage-minimal-available-percentage=25` and `storage-over-provisioning-percentage=100`. By the documented precheck (available − request ≥ 25% of maximum) a 60 GiB replica should fit (313 − 60 = 253 Gi > 202 Gi), so the refusal is not explained by the numbers the node CR shows. Treat the arithmetic as open: a stale disk scan, a reserved-space effect, or a Longhorn-side health condition can all produce it, and guessing here would send the recovery in the wrong direction.

**The recovery surface is thin, and one option must not be assumed.** `backups.longhorn.io` filtered by this volume: **0**. `snapshots.longhorn.io` for this volume: **0**. The cluster backup target is `s3://athanor-backups@us-east-1/longhorn/` and its `available` is `true`, so a backup-target sync may yet surface off-cluster copies — but as the cluster records them today there is **no restore point**, which means "restore from backup" is a hypothesis to verify, not a plan. If it fails, the only remaining path is recreating the claim, and the honest statement of that cost is: `media/music` (the Navidrome library) is re-acquirable but not regenerable from anything in the cluster, and the torrent/Soulseek trees are re-downloadable.

**Collateral, for the record.** `qbittorrent` Pending 21h, `navidrome` Pending 3h12m, `slskd`/`soularr` Pending since creation; `prowlarr` and `qui` are Running because they do not mount the claim. The Soulseek lane's own objects are healthy: `ExternalSecret media/slskd-secrets` `Ready=True`, `HTTPRoute slskd` `Accepted=True`/`ResolvedRefs=True`, PVC `media/slskd` `Bound` (2 GiB on `longhorn-strict-local`). Only the shared claim blocks those two pods.

## Specs

- **S1** Diagnosis before any mutation. The next session reproduces the fault and answers the arithmetic question in §Problem with primary evidence: the precheck inputs Longhorn actually used (`longhorn-manager` logs at `debug`/`info` for the volume, plus the disk entry it read), and whether the replica directory for `pvc-bf273f81-…` still exists under `/var/lib/longhorn/replicas/` on `athanor-node-01`. Check: the two answers quoted with their source lines. No `kubectl delete`, no `rm`, no PVC edit before this lands.
- **S2** Recoverable data is established before anything is discarded. Enumerate, read-only: the on-disk replica directory (S1), `backups.longhorn.io` and `snapshots.longhorn.io` for this volume, and a backup-target sync if the listing is stale. Check: an explicit "restore point exists / does not exist" verdict with the query that produced it.
- **S3** The pre-existing orphans are inventoried, not swept. The cluster carries 24 volume CRs in `detached` (18 `unknown`, 2 `faulted` including this one) and 39 replica CRs of which **22 have `started: false`**. Check: a table of volume CR → PVC that still exists (`kubectl -n media get pvc`) → replica count → estimated bytes, so that any cleanup is a named list and never a sweep. Deletion of any orphan is a separate per-item authorization (S5).
- **S4** Recovery choice is the operator's, recorded with its data-loss statement. Three options, in the order they should be *tested*, not the order they should be preferred: (a) recover in place if the replica data still exists; (b) restore from an off-cluster backup if S2 finds one; (c) recreate the claim and accept the loss. Check: the chosen option, the reason, and the loss statement written into §Log before execution.
- **S5** Destructive steps are authorized one at a time. Every command that deletes data, deletes a volume/replica CR, recreates a PVC, or frees disk is named in full (exact command, exact target) in §Log with the operator's approval recorded before it runs; `k3d`/prune-style carve-outs do not apply to the live plane. Check: a §Log line per destructive step, written before the step.
- **S6** Disk headroom is explained and, if it is the cause, restored deliberately. Whatever the S1 verdict, the post-recovery state must leave `storageAvailable` above the line Longhorn needs for the next 60 GiB replica, with the arithmetic shown. Check: the pre/post numbers side by side.
- **S7** All four blocked consumers return to `Running`+`Ready` without touching `apps/media/slskd/` or `apps/media/soularr/` — if either needs a manifest change to come up, that is a finding, not a fix to apply here. Check: `kubectl -n media get pods` and the two `flux get helmreleases` rows, captured.
- **S8** The deferred acceptance runs last, against the lane document, verbatim. `odd/tasks/soulseek-lane.md` T3: `GET /swagger` and `GET /metrics` answer through `slskd.athanor.local` from LAN/Tailnet; the transfer queue is empty; `soularr` logs a clean skip (no Lidarr = no wanted, no crash-loop); a hardlink probe on the shared claim (`/data` → same filesystem) succeeds. Check: one §Log entry quoting the four results, written into the lane document as its T3 evidence.
- **S9** Durability gap recorded, not silently accepted. This volume holds the music library and is in **no** backup group (`0` Backups, `0` Snapshots). Whatever the recovery outcome, the gap gets a home: either an entry in `docs/guides/arr-stack-pending-operations-analysis.md` or its own `fix/` slice enrolling `qbittorrent-data` in a snapshot/backup RecurringJob group. Check: the chosen home exists in the tree at close.
- **S10** Fresh session, this branch. Execution happens in this worktree (`~/workspaces/homelab.docs-odd-media-volume-recovery`), never from the session that opened it; manifest changes, if any, land on their own `fix/` branch with their own PR. Check: the executing session states its worktree and `git log --oneline -1` at start.

## Tasks

- T1 [ ] S1 — Reproduce the fault and answer the arithmetic: precheck inputs from `longhorn-manager`, and whether `/var/lib/longhorn/replicas/pvc-bf273f81-*` still exists on the node. Route: inline (read-only, one host+log batch). Evidence: RED shape is "the numbers still do not explain the refusal"; GREEN is the named cause.
- T2 [ ] S2 — Establish whether a restore point exists (Backups/Snapshots CRs, backup-target sync, on-disk replica data). Route: inline. Evidence: the existence verdict + the query.
- T3 [ ] S3 — Inventory the 24 detached volume CRs and the 22 `started: false` replicas; map to live PVCs; estimate bytes. Route: delegated (bounded read-only sweep, hands back a table). Evidence: the table in §Log.
- T4 [ ] S4 — Record the operator's recovery choice with its loss statement. Route: inline (decision, operator-owned). Evidence: the decision line in §Log.
- T5 [ ] S5 — Execute the chosen recovery, one destructive step per authorization. Route: inline, gated per step. Evidence: per-step §Log lines written before execution.
- T6 [ ] S6+S7 — Verify headroom arithmetic and that all four consumers are `Running`/`Ready` with no manifest change. Route: inline. Evidence: pod and HelmRelease state captured.
- T7 [ ] S8 — Run the Soulseek lane's deferred T3 acceptance and write the four results into `odd/tasks/soulseek-lane.md`. Route: inline. Evidence: the four observed results.
- T8 [ ] S9 — Give the missing-backup gap a home (pending-ops entry or a `fix/` slice). Route: inline. Evidence: the file that now carries it.
- T9 [ ] S10 — Close: PR for this plan, and the lane document's T3 box ticked with evidence. Route: inline. Evidence: PR link + commit SHAs.

## Log

- L1 (user, verbatim, 2026-11-13): "#446 mergeado, elimine la branch asi que vas a tener que crear un nuevo worktree para lo siguiente. Tira post-merge y testing. Y si estas listo, crea otro worktree y commiteá el ODD que ejeucto en sesion fresca, no en esta"
- L2 (evidence, 2026-11-13): the §Problem capture, taken read-only from the PR #446 implementation session after the merge reconciled. Read-only commands used: `flux get kustomizations`/`helmreleases`, `kubectl -n media get pods|pvc|externalsecret|httproute|cnp`, `kubectl -n longhorn-system get volumes|replicas|nodes|settings|backups|snapshots|backuptargets`, `kubectl -n longhorn-system logs -l app=longhorn-manager`. No mutation, no secret read. The post-merge acceptance it was meant to prove is blocked, and the block was traced to the storage plane: the lambda "my manifests are wrong" was tested and rejected (`ExternalSecret Ready`, `HTTPRoute Accepted`, `/app` PVC `Bound`), while every pod that mounts the shared claim is Pending, including two that predate the merge by hours.
- L3 (process, 2026-11-13): this plan exists because the human asked for the post-merge run and for the follow-up to be planned in a **fresh session, not the implementation one**. Routing: `live` lane, single writer, because the recovery mutates live Longhorn state. Two things are explicitly *not* decided here and must not be inferred by the executing session: (a) whether the media data is recoverable — that is T1/T2's verdict, not an assumption; (b) whether to delete any orphan — every deletion is its own authorization under S5, and the 22 stale replica CRs are suspicious but are not evidence of waste on their own.
