# longhorn-recurring-job-membership — make RecurringJob membership actually reach the volumes

Every workload in this repo declares Longhorn backup membership by putting `recurring-job-group.longhorn.io/<app>: enabled` on its PVC. Measured on 2026-11-13, that declaration **never reaches the volume**: a PVC label does not propagate, a PVC annotation does not propagate, every volume in the cluster carries only `recurring-job-group.longhorn.io/default: enabled`, and **no RecurringJob targets `default`**. The per-app groups (`qbittorrent`, `navidrome`, `slskd`, `qui`, `prowlarr`, …) have jobs but no members; the volumes have a group but no job. The fleet's scheduled protection is therefore inert, and five files in the tree assert the opposite.

Status: Active. Date: 2026-11-13 (last Status change).

Branch `fix/media-plane-hardening` from `forgejo/main` `b4608ae9`. Delivery: `ask-on-risk`. Test runner: none (live Longhorn state and read-only inventory; nothing runnable in CI).
Lane: live (the fix is Volume-CR membership on the live plane, and there is no pre-merge shape of it to validate in k3d).

## Problem

Found while closing item 3 of the media-volume recovery (the claim was believed to be in the `qbittorrent` group; it was in `default`). Evidence, all measured:

1. Every volume CR in `longhorn-system` carries `recurring-job-group.longhorn.io/default: enabled`; the only exception is headscale's `pvc-3848dcdf…`, which carries `headscale` **and** `default`, and whose PVC carries **no** recurring label at all — so even that one cannot be explained by propagation.
2. `kubectl -n longhorn-system get recurringjobs.longhorn.io` → groups in use: `authelia, forgejo, forgejo-runner, grafana, headplane, headscale, navidrome, openbao-transit, prowlarr, qbittorrent, qui, slskd, victorialogs, victoriatraces`. **`default` is not among them.**
3. Controlled probe (2026-11-13, thrown away afterwards): a 1 GiB PVC on `longhorn-media-retain` (`volumeBindingMode: Immediate`) with the group as an **annotation** produced volume `pvc-98c2fce6…` whose labels were `{"default":"enabled", "backup-target":"default", "longhornvolume":"pvc-98c2fce6…"}` — no `slskd`. The annotation form fails exactly like the label form every app uses.
4. Three volumes do hold snapshots (`pvc-1e033b0b…`, `pvc-3848dcdf…`, `pvc-55395abd…`). Their provenance is unknown and is the first task below — a snapshot that exists for a reason nobody can name is not coverage.

## Specs

- **S1** Census before repair: for every Longhorn volume, the PVC it backs (namespace/name), its storage class, its group labels, and the RecurringJob group whose membership it needs. Output is a table in §Log. Check: the table covers every volume and names the PVC resolution command used.
- **S2** Explain the three existing snapshots before touching membership: which object created them (`snapshots.longhorn.io` owner, a `VolumeSnapshot` CR, or a deleted `default`-group job). Check: one line per volume, with the query that produced it. No assumption that they are scheduled protection.
- **S3** The declarative path is decided once, not improvised per app. The candidates, in the order they must be *tested*: (a) StorageClass parameter `labels` (Longhorn supports labelling provisioned volumes from the class) — note `docs/conventions/longhorn-recurring-jobs.md` forbids class-wide `recurringJobSelector` on a **shared** class, and a per-app class is its own weight; (b) an operator runbook step (imperative label, the convention's step 2) plus a repo check that fails when a volume sits in a group with no job; (c) something else only if (a) and (b) are both refused with a reason. Check: the decision, the test that established it, and the convention updated to match reality.
- **S4** Membership is applied where it is missing, one authorization per volume (this is live state, and a wrong group means snapshots land in another app's retention). Check: per-volume §Log lines with the command, the volume id and the date, plus the label read-back.
- **S5** The files that assert the false mechanism are corrected in the same slice: `docs/conventions/longhorn-recurring-jobs.md` step 1, `apps/media/qbittorrent/base/storage/pvc-data.yaml` (its own CAVEAT block already suspected it), `apps/media/qbittorrent/base/storage/recurring-jobs.yaml` ("No post-merge label step"), and any app README that repeats it. Check: `rg -n 'copies PVC labels|Group membership rides the PVC label|fully declarative'` returns only text that matches the measurement.
- **S6** Verification per the convention's own checklist, not by inspection: jobs exist with cron/retain, each repaired volume carries its group, **at least one firing observed** (a snapshot listed after the next cron), and the restore drill recorded or explicitly deferred with a date. Check: the four boxes, pasted.

## Tasks

- T1 [ ] S1 — Volume→PVC→class→group census across the fleet. Route: inline (read-only, one batched query). Evidence: the table.
- T2 [ ] S2 — Provenance of the three existing snapshots. Route: inline. Evidence: one line per volume.
- T3 [ ] S3 — Decide the declarative path; test the SC `labels` parameter on a throwaway 1 GiB claim (create → inspect labels → delete PVC, PV and volume CR, verify zero leftovers) if it is the candidate. Route: inline. Evidence: the experiment and the decision line.
- T4 [ ] S4 — Apply membership to the volumes that need it, one authorization each. Route: inline, gated per volume. Evidence: per-volume §Log lines.
- T5 [ ] S5 — Correct the five misstatements. Route: inline. Evidence: the `rg` above.
- T6 [ ] S6 — Observe a firing; record the restore drill or defer it with a date. Route: inline. Evidence: the checklist.

## Log

- L1 (user, verbatim, 2026-11-13): "#460 mergeado. 2, 3 y 4 de 'lo tuyo', nada mio, hace todo vos, ejecuta. tira post-merge y testing!"
- L2 (evidence, 2026-11-13): the four measurements in §Problem, taken while closing item 3 of `odd/tasks/media-volume-recovery.md`. The probe PVC, its PV and its Longhorn volume CR were deleted and verified gone (`kubectl get pv | grep -c <id>` → `0`); it carried no data and existed for two minutes.
- L3 (state, 2026-11-13): **already done in this branch's session, before the plan was written** — the media claim's volume `pvc-81e01195-5265-499f-a9ec-ca7ef9e5a00f` received the imperative label `recurring-job-group.longhorn.io/qbittorrent=enabled` (the convention's step 2, the only path that works), read back as having **both** `default` and `qbittorrent`. The next 03:00 cron is the first chance to observe a firing (S6). Everything else in §Tasks is open and belongs to a fresh session: the census, the provenance of the three orphan snapshots, the declarative decision, and the per-volume membership for the rest of the fleet.
