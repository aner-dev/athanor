# backup-plane-coverage — the backup plane is declared, scheduled for two apps, and inert everywhere else

Branch `fix/backup-plane-coverage`, base `forgejo/main` (`ec63c946`). Discovery is done; this document carries the evidence so no task re-derives it. Four defects, one plane-of-record question, one controller decision already taken (S4 → `## Decision`).

## Specs

- **S1** (user, verbatim): "ok, entonces esto parece mostrar un gap con respecto a la backup infra strategy & longhorn config, cierto?"
- **S2** (user, verbatim): "Tenes infromacion suficiente para justificar un ODD plan en OTRO worktree de 'fix/storage-classes' o algo así? quiza debemos desplegar otro controller de longhorn? etc."
- **S3** (user, verbatim choice): "fix/backup-plane-coverage (los 4)" — D1 decisión CSI, D3 cobertura de RecurringJobs, D4 alineación a `longhorn-postgres`, D2 Velero como slice 2 o diferido con razón explícita.
- **S4** (user, verbatim): "elegí vos la decision mas adecuada. Cual es la mas optima a largo plazo? cual tiene mas potencial de funcionalidad? cual es la mas usada en prod cloud envs?" → answered in `## Decision`; the parent owns it and tasks implement it.
- **S5** (inherited constraints): `forgejo` canonical; `--base forgejo/main`; `scripts/check-base-integrity.sh --base forgejo/main --all` before push; no secret values printed; TDD per task where a runnable check exists; every task closes with a `Risk:` line; auto-merge is armed per PR (never push to a PR branch after a merged green).
- **S6** (ADR-082, binding, quoted): "**Velero is the single offsite file-backup plane.** … Barman keeps owning Postgres PITR; Longhorn keeps owning fast local rollback (snapshots) plus on-demand S3 for pre-upgrade and self-DR. No byte backed up twice."
- **S7** (guide, binding, `docs/guides/storage-management.md:26`): `longhorn-postgres` is the class for **ALL** CNPG database workloads (ADR-023) and "Velero volumePolicies match on exactly this class name for the CNPG skip rule".

## Decision (S4)

**`kind: VolumeSnapshot` becomes real here; Longhorn RecurringJob keeps the scheduled lane. Neither is deleted.**

| Lane | Mechanism | Why it, and not the other |
| --- | --- | --- |
| Scheduled local rollback | Longhorn `RecurringJob` (`snapshot` / `backup` tasks, groups, RETAIN) | A `VolumeSnapshot` is one object per volume per moment; it cannot express "daily, retain 7, group=app". Longhorn's own scheduler is the only place that retention exists |
| On-demand / portable / pre-upgrade | CSI `VolumeSnapshot` (needs `snapshot-controller`) | Standard API, GA since k8s 1.20, the only portable form: every cloud CSI driver (EBS, PD, Azure Disk, Ceph) exposes it, and every backup product (Velero, OADP, Kasten) speaks it |
| Offsite objects + owned file PVCs | Velero + Kopia (ADR-082, not yet deployed — D2) | Already decided; needs `deployNodeAgent` and a working BSL, not a different snapshot API |

Answers to the three questions in S4:

1. **Most optimal long-term:** both, split by lane, as above. The portable standard for snapshots, the vendor scheduler for retention. Installing `snapshot-controller` is the only one of the two that is *missing* — Longhorn's scheduler already works here (four RecurringJobs run; a native `Snapshot` CR on the 50Gi forgejo volume reached `readyToUse` in ~20 s, online, zero downtime).
2. **Most functionality potential:** the CSI side. `VolumeSnapshotContent` (pre-provisioned snapshots), restore-to-new-PVC without touching Longhorn internals, and `VolumeGroupSnapshot` (beta, k8s 1.31+) for **atomic multi-volume** snapshots — the thing a `db` + `db-wal` pair actually needs, and Longhorn's native CR has no equivalent.
3. **Most used in production/cloud:** `VolumeSnapshot`, by a wide margin — it is the Kubernetes API, not a vendor object. Longhorn `RecurringJob` is correct *for Longhorn* and portable to nothing; a cluster that only ever snapshots through it cannot move to Rook, Ceph or a cloud driver without rebuilding the lane.

Cost of the decision: one upstream Deployment (`kubernetes-csi/external-snapshotter` `snapshot-controller`) + RBAC. The CRDs and both `VolumeSnapshotClass` objects already exist. Explicitly **not** a Longhorn component — Longhorn ships only the `csi-snapshotter` sidecar (handles `VolumeSnapshotContent`), never the cluster-wide controller that turns a `VolumeSnapshot` into one.

## Problem — four defects, measured 2026-10-31

- **D1 — `kind: VolumeSnapshot` is inert.** Created `VolumeSnapshot forgejo-data-post17-20261031` (ns `forgejo`, class `longhorn-snap`): after 110 s `readyToUse=<none>`, **zero** `VolumeSnapshotContent`, **zero** events. `kubectl get deploy -A` shows `longhorn-system/csi-snapshotter` only — no `snapshot-controller` anywhere. The dead letters follow: `apps/linkding/base/storage/volume-snapshot.yaml` (not applied — `No resources found in linkding namespace`), and both classes in `infrastructure/controllers/core/storage/longhorn/base/storage/snapshot-class.yaml`. The snapshot that *did* work was the native CR (`longhorn-system/forgejo-data-post17-20261031`, `readyToUse=true`, 2 741 145 600 B, `spec.labels.resource-policy=keep`, `children=map[volume-head:true]`).
- **D2 — the offsite plane is not deployed, on purpose.** `infrastructure/controllers/extended/storage/kustomization.yaml:7-8`: `#  - ./velero/production` + `# TODO: velero deployment is not ready yet`. Zero Velero pods. ADR-082 records why it stalled: `deployNodeAgent` unset (so Kopia never moves data), a CSI initContainer pinned to `velero-plugin-for-csi:v1.10.0` — **a tag that does not exist**, and the plugin has been in Velero core since 1.14. Net effect: no k8s-object backup, no owned-file offsite, single node.
- **D3 — coverage is two apps out of the whole cluster.** Live RecurringJobs: `grafana-daily-snapshot`/`-weekly-backup`, `headscale-daily-snapshot`/`-weekly-backup`. **Uncovered:** `forgejo/forgejo-data-pvc` (50Gi), `openbao/data-openbao-openbao-0` (15Gi) + `openbao-transit-pvc` — the secrets SSOT —, `victorialogs` (10Gi), `victoriatraces` (10Gi), `headplane` (1Gi), `forgejo-runner` (1Gi). A pod `openbao-snapshot-backup-29856300-h2gpf` has sat in `Init:ImagePullBackOff` for **24 days**: an attempt that died and nobody read the alert.
- **D4 — class drift against the binding rule.** The only live CNPG cluster (`forgejo/forgejo-db-1`, `forgejo-db-1-wal`) runs on `longhorn-strict-local`; `longhorn-postgres` exists and **no PVC uses it** (`kubectl get pvc -A`). S7 keys Velero's CNPG skip rule on that exact class name, so the day Velero lands it would try to move database volumes it is supposed to skip. This is not a rename: a CNPG PVC's storage class cannot change in place.

## Scope

In: the `snapshot-controller` deployment; Longhorn RecurringJob coverage for the uncovered PVCs whose lane is "snapshots" (not the Barman lane); the D4 decision and its implementation or documented exception; the D2 Velero repair as its own slice; docs/ADR updates so the guide stops describing machinery that is absent.

Out: restoring anything; changing the 4-bucket taxonomy (ADR-047) or the Barman lane (ADR-052); CNPG data migration as a side effect of D4; any change to `secrets/contract.yaml`.

## Tasks

| ID | Spec | Route | Risk | State |
| ---- | ---- | ---- | ---- | ---- |
| T1 | S4 | inline (docs) | none | done (`7ac1bfd5`) — ADR-108 recorded + INDEX row + guide §5.3/§5.4/§6 pointers |
| T2 | S4, D1 | delegated writer (controller + RBAC + kustomization + k3d validation) | **5** (delivery/environment) | done (partial, `627f5c19`) — manifests green (kubeconform 6/6, dry-run + can-i yes, no CRD fight); live `readyToUse` gate NOT RUN, needs human rootful loop; `snapval` disposable still running (teardown human-owned) |
| T3 | D3 | delegated writer (per-app `recurring-jobs.yaml` + kustomization) | **1** (data) — review corrects the commit's `Risk: none` (weekly S3 backups add offsite writes; the CronJob image pin changes runtime behavior); carry item 1 in the PR body | done (`00bf4108`) — 6 snapshot-lane pairs (daily snapshot + weekly S3 backup, per-app groups); `openbao-snapshot-backup` CronJob REPAIRED (image pinned to `openbao/openbao:2.6.2`) with raft-native lane verdict; `openbao-transit` pair added; DB volumes deliberately unenrolled (Barman-owned) |
| T4 | D4, S7 | inline decision + delegated writer | **1** (data) | done-decision (`111da73e`) — direction (a) staged: atuin → linkding → forgejo via §5.8 Barman PITR, gated on T5 (skip rule goes live with Velero) + live backup proof; interim drift stays documented in §5.8 + ADR-104, never an ADR-023 edit; no implementation pre-merge (correct — migration needs T5 live first) |
| T5 | D2, S6 | delegated writer | **5** (delivery/environment) | done (`c19ba739`) — `./velero/production` uncommented (chart 7.1.0, Kopia, node-agent on); BSL single shared `prefix: velero/` (per-app prefixes impossible on one BSL — Barman keys never collide with it); provider-less `default` VSL fixed (`provider: aws`); live backup/restore to RustFS pending post-merge (velero-track T4 owns it) |
| T6 | S5 | inline | none | done — slices: `7ac1bfd5` T1, `00bf4108` T3 (Risk: item 1 per review correction), `c19ba739` T5 (Risk: item 5), `111da73e` T4-decision, `6388ed41` T2-partial (Risk: item 5); base-integrity + check-adr green on `ec63c946`; live gates (T2 readyToUse, T5 backup/restore) pending human post-merge; push/PR human-owned |

## Log

- **L1** (user, verbatim): "ok, entonces esto parece mostrar un gap con respecto a la backup infra strategy & longhorn config, cierto? Tenes infromacion suficiente para justificar un ODD plan en OTRO worktree de 'fix/storage-classes' o algo así? quiza debemos desplegar otro controller de longhorn? etc."
- L2 (user, verbatim choices): scope "fix/backup-plane-coverage (los 4)"; D1 "elegí vos la decision mas adecuada. Cual es la mas optima a largo plazo? cual tiene mas potencial de funcionalidad? cual es la mas usada en prod cloud envs?" → `## Decision`.
- L3 (discovery carried from `odd/tasks/forgejo-17-upgrade.md` T4, 2026-10-31): the pre-17 PVC snapshot was never taken; a post-17 one now exists (`forgejo-data-post17-20261031`); the CSI path was found inert while taking it. Storage discovery recorded in Engram obs 1311.
- L4 (T4 decision, 2026-11-01): direction (a) — recreate CNPG clusters on `longhorn-postgres` via guide §5.8 Barman PITR, staged atuin (2Gi) → linkding → forgejo, gated on T5 + live backup proof. (b) label-based skip rejected: zero supporting evidence, every skip ref is class-name based. (c) ADR-023 edit rejected: immutable per ADR-053 §3; interim drift stays documented in §5.8 + ADR-104. Rationale: classes are parameter-identical today and the skip rule is comments-only until Velero lands, so this is governance, not a fire — no live restore runs pre-merge from this slice.
- L5 (fresh review session, 2026-11-01): verdict LISTO CON FIXES MENORES; this commit is the fix. T1/T3/T4/T5 rows corrected pending→done with real SHAs (the T6 close message cited SHAs `0b1f32ca`/`e1eb8ab1`/`dfb072ba`/`1fe7f478`/`627f5c19` that do not exist on this branch — errata recorded here, history left untouched). T3 `Risk: none` NOT sustained → item 1 (data); PR body must carry it. Guide §5.3/§5.4/§6 re-baselined to the as-built manifests (single `velero/` BSL prefix, Velero reconciled, controller landed). Kubelinter: 4 findings on the new `snapshot-controller.yaml` ACCEPTED (upstream-verbatim, signal-only) + pre-existing openbao findings ACCEPTED (identical on base). Deferred gaps confirmed well-deferred: T2 `readyToUse` live proof (needs human rootful loop), T5 backup/restore post-merge, per-app BSL split on 2nd pilot, unvendored `groupsnapshot` CRDs, undocumented `token` key, CNPG migration gated on T5.
- L6 (gap-closure, 2026-11-01): the two executable L5 gaps are now closed — `groupsnapshot` CRDs vendored (3 files, upstream v8.7.0 byte-identical, +kustomization entries) and `token` documented as synced-without-consumer in `external-secret.yaml` (`secrets/contract.yaml` untouched per proposal skill). Still human/post-merge owned: T2 `readyToUse` live, T5 backup/restore live, `snapval` teardown, push/PR, and the two PR-body disclosures (T3 Risk item 1, T6 SHA errata).
