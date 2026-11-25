# ADR-146: Single Writer Per Backup Repository

## Status

Accepted

- **Date:** 2026-11-25
- **Deciders:** Aner
- **Technical Domain:** Storage

## Context

The backup plane is Velero 1.14 with `uploaderType: kopia`, running on a single
node whose one NVMe holds Longhorn, RustFS and the git repositories. It pins a
**patched fork** of Kopia 0.16.0 (`github.com/project-velero/kopia`, pseudo-version
dated 2024-04-17) while upstream Kopia is at 0.22.x. Velero creates one Kopia
repository per namespace under a single BackupStorageLocation prefix and runs
repository maintenance as a per-repository Kubernetes Job (Kopia default cadence:
hourly).

Two extensions were proposed and evaluated (`docs/research/backup-plane-extension-roi.md`):

1. **`kopiur`**, a Rust Kubernetes operator that makes a Kopia repository a CRD
   (`Repository`, `SnapshotPolicy`, `SnapshotSchedule`, `Maintenance`,
   `SnapshotReplication`, …). It is alpha (`v1alpha1`, *"the CRD surface may still
   change between releases"*), it shells out to the `kopia` binary, it manages its
   own repositories **and** its own maintenance lease, and nothing in it documents
   coexistence with Velero.
2. **A Kopia UI**, first-party (`kopia server` serves the `kopia/htmlui` assets by
   default) or third-party (`joachimdalen/kopia-alternate-ui`, a front-end over one
   `kopia server` instance per repository). There is no UI-only process: the UI
   *is* a full Kopia client.

Both create the same condition: a second writer, or a second maintenance owner, or
a client six minor versions away from the repository format's writer, acting on the
disaster-recovery copy of the cluster.

## Decision

1. **One writer and one maintenance owner per Kopia repository.** For the Velero
   repositories that writer is Velero alone — its server, its node-agent and its
   maintenance Jobs. No other process opens those repositories for writing.
2. **`kopiur` is not adopted.** It is rejected as a *second* plane on any timeline.
   It remains a legitimate candidate only as a **replacement** plane, under the
   conditions in §Revisit triggers.
3. **No Kopia UI is deployed against a Velero-owned repository**, first-party or
   third-party. Version skew (0.16 fork vs 0.22.x upstream), delete-by-default
   posture, and resident decryption key are independently sufficient, and the
   requirement it serves does not exist: listing backups is a read-only
   `kubectl`/harness operation.
4. **Verification stays tool-side, not GUI-side.** Repository and snapshot state is
   read with `kubectl` against `velero.io/v1` and with
   `tests/scripts/test-velero-kopia-plane.sh`. A one-off read-only Kopia client
   pinned to the same 0.16 build is permitted for a restore verification, never as
   a running service.
5. **The host-level lane is out of scope.** If the ADR-111 Kopia host repository
   lands, a UI there is a separate decision: we would own both the writer and the
   binary version, which removes the skew objection.

## Considered Options

| Option | Verdict | Why |
| --- | --- | --- |
| Status quo: Velero as the only writer, CLI/harness for inspection | **Accept** | Zero new blast radius; the plane's correctness rests on a single writer that the maintenance lease already assumes |
| `kopiur` alongside Velero | **Reject** | Two schedulers, two movers and two maintenance owners over one bucket on one disk; no documented coexistence; alpha CRDs on the recovery path |
| `kopiur` as the replacement plane | **Defer** | Genuinely better API shape (policy, replication, maintenance as objects), but the risk bought is restore correctness after a year of maintenance, which no star count measures |
| First-party `kopia server --ui` on the Velero repo | **Reject** | Full read-write-delete client holding the key, six minors ahead of the writer, while Velero's `repoLocker` is in-process and cannot serialise against it |
| `kopia-alternate-ui` | **Reject** | Not a repository client at all: it proxies `kopia server`, so it inherits every hazard above and adds a browser-side credential store |
| Read-only client pinned to the 0.16 fork for a one-off restore check | **Accept, narrowly** | No maintenance ownership, no writes, matching version — useful for verification, harmless as a non-service |

## Consequences

### Positive

- The repository has exactly one writer and one maintenance owner, which is the
  assumption Velero's per-repository maintenance Job already makes.
- No new component holds a copy of the decryption key of the recovery plane.
- The version-skew hazard is removed by not introducing a second client, rather
  than managed by hoping two versions inter-operate.
- The evaluation is on record, so the next "there is a Rust operator / there is a
  UI" suggestion starts from evidence instead of being re-litigated.

### Negative / Trade-offs

- **No GUI.** Browsing snapshots is `kubectl` and the harness. Accepted
  deliberately: the alternative is a delete-by-default surface over the copy of
  last resort.
- **Velero's API shape stays worse than kopiur's.** Velero has no first-class
  policy, replication or maintenance objects; that cost is now a recorded,
  reasoned "not yet" rather than an oversight.
- **Rejection is not a proof of safety.** Nothing here improves coverage: the plane
  still covers one namespace, still has no "zero successful backups in 24h" alert,
  and its object store still shares the node's single NVMe
  (`docs/conventions/backup-lanes.md` §7). This ADR protects the plane from new
  writers; it does not make the plane complete.

## Revisit triggers

- Velero moves to a maintained upstream Kopia (≥ 0.22, no fork) — the version-skew
  objection to a UI dissolves; reopen the UI question with read-only and
  version-pinned deployment as the baseline.
- Velero is retired or replaced by a project with S3-compatible CRD parity and Flux
  manageability — reopen `kopiur` as the **replacement** plane, with the migration
  proof: single writer, one bucket client, restore from the oldest retained snapshot
  after at least one full maintenance cycle.
- Kopia upstream drops its multi-version compatibility promise — single-writer stops
  being a preference and becomes a hard requirement, and every future client
  decision must cite the new promise.
- A restore failure is traced to repository maintenance — investigate the writer set
  before loosening it; a corrupted repository is not evidence that a second writer
  would have helped.

## Related ADRs

- [ADR-082](082-velero-kopia-backup-plane.md) (accepted: Velero + Kopia plane, "no byte backed up twice")
- [ADR-047](047-rustfs-s3-buckets-naming-convention.md) (bucket taxonomy; the offsite mirror claim still unimplemented)
- [ADR-052](052-cloudnativepg-databases-s3-storage-rustfs-strategy-standardization.md) (Barman owns Postgres bytes)
- [ADR-067](067-core-vs-extended-controller-tiers.md) (Velero is extended tier, not core)
- [ADR-111](111-host-level-backup-lane.md) (standalone Kopia for the host lane; the UI question there is separate)

## References

- `docs/research/kopia-engine-architecture.md` — engine layers, the Velero composition, the version-skew constraint
- `docs/research/backup-plane-extension-roi.md` — kopiur and UI ROI, org-credibility analysis, verdicts
- `docs/conventions/backup-lanes.md` — R1-R10, the per-deployment rules this decision sits beside
- kopiur: <https://github.com/home-operations/kopiur> · Kopia compatibility: <https://kopia.io/docs/advanced/compatibility/>
- Velero repository maintenance: <https://velero.io/docs/v1.14/repository-maintenance/>
