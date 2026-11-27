# ADR-114: arr-stack Media Storage Strategy

- **Status:** Proposed
- **Date:** 2026-11-10
- **Deciders:** Aner
- **Technical Domain:** Storage

## Context

The arr-stack needs one shared filesystem: hardlinks and atomic moves only
work within a single filesystem, and splitting the library across volumes
turns every *arr import into a slow full copy while the torrent is still
seeding. During review, the belief "Longhorn duplicates the data" put the
chosen class in doubt and blocked the Radarr/Jellyfin slices behind an
L0.5 namespace/topology question.

## Decision

Adopt `longhorn-media-retain` (`numberOfReplicas: "1"`, xfs, Retain,
`allowVolumeExpansion: true`) as the StorageClass of the single shared
`/data` volume for the whole arr family, and forbid splitting the media
library into one PVC per media type or per namespace.

## Consequences

- The `media/` backup lane (Longhorn snapshots + RecurringJobs) keeps working;
  `local-path` has no snapshots, so keeping Longhorn preserves the backup
  plan instead of trading it for unmeasured IOPS savings.
- Replica 1 is one copy: there is no 2x disk cost. The remaining overhead is
  the userspace engine plus the revision counter (unmeasured; no benchmark
  exists in-repo).
- A future class change is a data move, not a flag flip (PVCs are immutable).
- The L0.5 namespace decision (single `media` namespace vs per-app namespaces)
  is now the only structural blocker before Radarr/Jellyfin, and it is
  recorded in `docs/guides/arr-stack-storage-strategy.md`, not here.

## Considered Options

- `local-path-retain`: rejected — no snapshots and no expansion; removes the
  backup lane to save an unmeasured overhead.
- `hostPath`: rejected — outside GitOps, no lifecycle, no snapshots.
- One PVC per namespace sharing the data: rejected — a PVC cannot be mounted
  cross-namespace, and separate volumes break hardlinks.
- One volume per media type: rejected — stranded free space, N× PVC/CNP/
  RecurringJob management, re-categorization becomes copies.

## Related ADRs

- ADR-012 (Longhorn bind-mount backing)
- ADR-047 (`athanor-media` re-downloadable, no offsite backup)
- ADR-072 (overlay contract; base shape vs instance values)
- ADR-104 (class governance; supersedes ADR-023 governance half)
- ADR-108 (snapshot lanes: Longhorn scheduler for retention)
