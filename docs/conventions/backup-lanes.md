# Backup lane standard

Every workload answers one question before it merges: **who owns its bytes, and
by which lane are those bytes recoverable?** This convention is binding for
every new or changed workload. It owns the *rules* and how each rule is
verified; the per-lane matrix it enforces lives in
[storage-management §5.3](../guides/storage-management.md) and is referenced,
never restated here.

Split of ownership: this convention = WHY and WHEN; `docs/guides/storage-management.md`
= the lane matrix and per-lane mechanics; `.agents/skills/storage/SKILL.md` =
storage authoring; `.agents/skills/velero-backup/SKILL.md` = operating the
Velero/Kopia plane; `.opencode/skills/workload-decision-review/SKILL.md` = the
read-only verdict that applies this standard to a workload.

## 1. Why Velero is not a Cilium-class gate

Velero is **extended** tier (ADR-067), not core. The distinction is not
importance, it is *what breaks when the component is absent*:

| Kind | Examples | Missing ⇒ | Gate shape |
| --- | --- | --- | --- |
| Availability dependency (core) | Cilium, Longhorn, CNPG operator, CoreDNS | The workload **does not run** | Hard: cannot merge, cannot reconcile |
| Recoverability capability (extended) | Velero + Kopia, Barman schedule, Longhorn RecurringJob | The workload runs and **cannot be recovered** | Verdict: must be *declared*, not necessarily *present* |

Consequence, and the correction this convention makes: making Velero mandatory
"like Cilium" is the wrong gate, because the failure mode is quiet and delayed,
not immediate. What is mandatory in every deployment is the **backup verdict**
— the declaration in R1. A workload with a correct, recorded, honest "no backup,
because X" is compliant. A workload with no declaration is not, even if a backup
schedule happens to cover it by accident.

## 2. Rules

| # | Rule | Verified by |
| --- | --- | --- |
| **R1** | **Byte ownership is declared.** Every workload carries exactly one verdict from the closed set: `stateless` · `barman` · `kopia-velero` · `snapshot-only` · `reconstructible` · `app-native-export`. "No backup" is legitimate only when the verdict names *why* (re-downloadable, cache, producer-owned). `app-native-export` is for a component that ships its own consistency-preserving export, which therefore must NOT also be copied by Velero/Kopia (ADR-151, OpenBao: `docs/guides/openbao-backup-strategy.md`). | Verdict row in the workload's decision review; `deployment-intent.md` when the intent is pasted |
| **R2** | **One byte, one lane.** No PVC may be covered by two lanes (ADR-082 decision 1). Exclusion must be *effective*, not declarative: `velero.io/exclude-from-backup: "true"` on the PVC/PV (ADR-145 `inheritedMetadata.labels` for CNPG), never only a pod annotation — see §5. | `tests/scripts/test-velero-kopia-plane.sh` exclusion invariant |
| **R3** | **Same-disaster-domain copies are rollback, not backup.** A Longhorn volume snapshot on the only NVMe survives neither disk loss nor host loss. It is named `rollback` in the verdict, never `backup`. | Verdict wording; §6 failure-domain column |
| **R4** | **RPO/RTO class is declared and satisfied by the lane.** Each workload picks a class from §6; the class fixes the maximum acceptable data loss and the lane that satisfies it. Schedules are cluster-wide constants, never per-workload improvisation. | Verdict row + the live Schedule/ScheduledBackup/RecurringJob it cites |
| **R5** | **Restore is proven, not assumed.** `Backup Completed` proves nothing about recoverability. Proof = a `PodVolumeBackup` with a real `snapshotID` **and** a documented restore drill with content verification (routine `pg_dump`/sqlite `.backup` restore, never a live-file `tar`) into a scratch namespace. | Harness GATE + drill date recorded in the workload's verdict or the guide |
| **R6** | **Every declared capability has a reader.** An intent label with no consuming controller is dead weight and must not be added (ADR-104 removed `athanor.io/velero-backup` and `athanor.io/rustfs-backup` for exactly this). | `rg` for the label key; `scripts/check-vmrules.sh` for metrics-side analogues |
| **R7** | **The plane alerts on itself.** Zero successful backups in 24h, a non-`Available` BackupStorageLocation, or a `BackupRepository` that is not `Ready` must reach ntfy. A backup plane without an alert is a plane that is off without saying so. | VMAlert rule + harness exit code; WARNs are SIGNAL, not silence |
| **R8** | **What the plane does not cover is named with its owner.** CRDs, SOPS secrets, host state and the storage substrate are outside every in-cluster lane and each needs a named owner (§7). | Verdict + §7 table row |
| **R9** | **Restorability implies portability.** A workload must restore into a *different* namespace without touching the source (no implicit cluster-scoped references, no `local-path-delete` PVCs behind canonical data, image pulls resolvable). | Restore drill with namespace mapping |
| **R10** | **One writer and one maintenance owner per repository.** Only Velero writes the Velero-owned Kopia repositories; no second client — operator, `kopia server`, UI or ad-hoc shell — opens them for writing or claims maintenance (ADR-147). The host lane's repository (ADR-111) is a separate plane with its own writer. | ADR-147; the harness `BackupRepository` invariant; a new client is a review question, never a config default |

## 3. Two gates, deliberately different

The rules above are enforced at two points, and confusing them is what makes
backup governance either theatre or a review tax.

- **Deployment gate (per PR, cheap): R1 only.** The review must see a declared
  verdict with its evidence. Nothing live is required at merge time — a
  workload may legitimately merge with a lane marked `PROVISIONAL` **only** when
  the verdict names the follow-up that removes the provisional status.
- **Coverage census (periodic, L6): R1 against reality.** A repeatable census
  reconciles declared verdicts with what the cluster actually backs up, and
  opens gaps for the difference. It never blocks an app PR; it produces the
  remediation backlog.

Rejected alternative: coverage as a per-PR gate. It forces a live `Backup
Completed` for every workload that touches a PVC, which taxes every app PR, and
on a single node it makes review-time schedules compete for NVMe I/O. It also
contradicts ADR-047/ADR-082: forcing coverage of re-downloadable media produces
backups that must not exist.

## 4. Kopia: capability is unconditional, application is not

Kopia is not a product deployed next to Velero. It is Velero's file-system
backup uploader, embedded in the server binary and in the `node-agent`
DaemonSet. `uploaderType: kopia` + `deployNodeAgent: true` is **cluster
capability** and is always on; it is not re-decided per workload.

Application to a workload's volumes is a per-workload decision with four
outcomes, three legal:

| Outcome | When | Mechanism |
| --- | --- | --- |
| `barman` | CNPG Postgres | WAL archiving + `ScheduledBackup` (ADR-052). **Excluded** from Velero — R2 |
| `kopia-velero` | Owned canonical file data with no other lane (sqlite, bookmarks, history, keys) | Velero `Schedule` + Kopia mover to the RustFS BackupStorageLocation |
| `snapshot-only` | Rollback wanted, no offsite needed | Longhorn RecurringJob (`docs/conventions/longhorn-recurring-jobs.md`) |
| `reconstructible` | Cache, queues, re-downloadable media | Nothing. Rebuild is the recovery procedure |

The prohibition: the same bytes in two lanes (ADR-082 decision 1, "no byte
backed up twice"). The trap that makes this rule fail silently:

- With `defaultVolumesToFsBackup: true`, a volume named in
  `backup.velero.io/backup-volumes-excludes` is **not skipped — it falls back to
  a snapshot**. Excluding bytes from backup at volume level therefore does not
  exclude them; it reroutes them. Real exclusion is at resource level
  (`velero.io/exclude-from-backup` on the PVC/PV) or through `volumePolicies`.
- A CSI/Longhorn snapshot is **rollback inside the same failure domain**, even
  when Velero takes it. Only data movement (`snapshotMoveData` / FSB to the
  object store) leaves the node.

### Two Schedule shapes, chosen by namespace composition

The mechanism is the same everywhere; what changes is which volumes are
*eligible*. Pick by what the namespace contains:

| Namespace composition | Schedule defaults | How a workload gets in |
| --- | --- | --- |
| **Uniform** — every volume belongs to the same lane | `defaultVolumesToFsBackup: true`, `snapshotVolumes: true`, `snapshotMoveData: true` | by being in the namespace. Precedent: `headscale-daily-file-offsite` |
| **Mixed** — canonical configs next to bulk data | `defaultVolumesToFsBackup: false`, `snapshotVolumes: false` | opt-in per pod: `backup.velero.io/backup-volumes: <volume>`. Precedent: `media-canonical-daily` (mylar3's `config` only) |

Why the mixed shape inverts both defaults: in a namespace that holds ~18 app
configs *and* a 60 GiB library, any implicit default either copies the library a
second time (R2) or snapshots it through `snapshotMoveData` — the same trap as
`backup-volumes-excludes` (§4). **`snapshotVolumes: true` is the dangerous default
in a mixed namespace**, not the safe one.

Why not one Schedule per workload: each adds an object, a window and a maintenance
surface on a single node. The namespace owns the *exclusion* decision; the pod
annotation owns the *inclusion*.

## 5. RPO/RTO classes

Declared per workload; the lane must satisfy the class, not the reverse. Numbers
are targets the current cluster-wide schedules satisfy — measured RTO comes from
the drill in R5 and is recorded there, never assumed.

| Class | Typical workloads | RPO target | RTO target | Satisfying lane |
| --- | --- | --- | --- | --- |
| **A — control plane / identity** | Headscale, Forgejo, Authelia state, OpenBao (host lane) | ≤ 1h (continuous where the engine allows) | ≤ 1h | Barman (WAL) or a WAL-safe file copy on schedule |
| **B — canonical app data** | Bookmark/history sqlite, small owned file state | ≤ 24h | ≤ 2h | `kopia-velero` daily + Longhorn daily snapshot |
| **C — rebuildable** | Arr stack, media libraries, caches | n/a (rebuild) | Rebuild time | `reconstructible`; archive the *index*, not the bytes |
| **D — ephemeral** | Scratch, tmp, transcode workspaces | n/a | n/a | Nothing, on purpose |

Cluster-wide schedule constants (single-node I/O staggering):
Barman 10:00 · Velero `30 14 * * *` · Longhorn snapshots `0 3 * * *` ·
Longhorn weekly S3 `0 4 * * 0`. The Velero window moved off 11:00 because the
node reboots there; ADR-082 records the exception.

## 6. What Velero does not cover

| Not covered | Real owner |
| --- | --- |
| CRDs themselves | Vendored manifests in git (`infrastructure/crds/**`), `upgradeCRDs: false` |
| SOPS-encrypted secrets | git + OpenBao; never a Velero object |
| Host state outside Kubernetes (`~/.engram`, `machine.kdbx`, browser profiles, repos) | Host-level lane, ADR-111 (standalone Kopia to an external destination) |
| The storage substrate (Longhorn engines, the NVMe itself) | Longhorn self-DR + hardware redundancy; out of scope of every in-cluster lane |
| Bootstrap-layer state (Flux secrets, cluster bring-up) | git + the bootstrap runbook |
| Operator state that is a number, not bytes (seal keys, tokens) | KV ceremony in OpenBao, recorded in git |

## 7. Open drift with owners

Recorded here so no reader mistakes the plane for complete:

1. **"Offsite" is currently a fiction.** RustFS is `replicaCount: 1` on a
   `local-path-retain` PVC on the same NVMe as Longhorn and the Forgejo repos.
   Kopia→RustFS protects against deletion and corruption; it does not survive
   losing the disk or the host. ADR-047 states that `athanor-backups` and
   `athanor-vault` are mirrored offsite, and no implementing manifest exists.
   Owner: a storage/offsite lane, not this convention.
2. **Coverage is one namespace.** The live `headscale-daily-file-offsite`
   Schedule includes `headscale-system` only (pilot scope). Every other
   namespace with canonical file data is uncovered by the offsite lane today.
3. **The plane failed 22 of 23 days silently.** Fixed root causes (maintenance
   pod name, reboot window) but no "zero successful backups" alert exists yet —
   R7 is a rule with no implementation.
4. **Provisional verdicts age into lies.** The `workload-decision-review`
   Velero line said "engine pending" long after the engine landed; the census in
   `odd/tasks/velero-backup-coverage.md` exists to catch the next occurrence.

## References

- ADR-082 (Velero + Kopia plane), ADR-047 (bucket taxonomy), ADR-052 (Barman),
  ADR-067 (core vs extended tiers), ADR-104 (backup ownership arbiter),
  ADR-111 (host-level lane), ADR-145 (CNPG class governance)
- `docs/guides/storage-management.md` §5.2-§5.6 — lane matrix, classes, minimal
  CNPG stanza, snapshot naming
- `docs/guides/velero-kopia-verification.md` — the done-ness harness and its
  layer-by-layer mapping
- `docs/conventions/longhorn-recurring-jobs.md` — scheduled snapshot/backup jobs
