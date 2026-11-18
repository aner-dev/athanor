# arr-stack Storage Strategy (curated context)

Decision: keep `longhorn-media-retain` for the single shared `/data` volume.
Status of the decision: decided 2026-11-10 by operator; recorded normatively in
[ADR-114](../adr/114-arr-stack-media-storage.md) (Proposed until accepted).

## Decision

- One shared volume `/data` on StorageClass `longhorn-media-retain`
  (replica 1, xfs, Retain, `allowVolumeExpansion: true`,
  `dataLocality: best-effort`).
- No split by media type into multiple PVCs. Categories are directory layout,
  not volumes (see Layout below).
- Per-app sqlite/configs stay separate on `longhorn-strict-local` (unchanged).

## Comparison that settled it

| Axis | `longhorn-media-retain` | `local-path-retain` |
|---|---|---|
| Data copies | 1 (single copy, no duplication) | 1 (node directory) |
| fstype | xfs | inherits node FS |
| Reclaim | Retain | Retain |
| Expansion | yes (`allowVolumeExpansion`) | no (PVC is immutable) |
| Snapshots | yes (the `media/` backup lane) | no |
| Overhead | userspace engine + revision counter (unmeasured) | zero |

SSOT: `infrastructure/crds/system/storage-classes/storage-classes.yaml`.

## Myth vs reality

`numberOfReplicas: "1"` means **one** copy. No class in the SSOT exceeds 1.
"Longhorn duplicates the data" is false at replica 1 — the real cost is engine
IOPS overhead, not 2x disk. The 2x duplication only appears if the storage is
split across several PVCs (a copy per import + broken seeding), which
constraint 1 of `odd/tasks/arr-stack-first-deployment.md` forbids.

Switching class later is a move, not a flag: PVCs are immutable, so a class
change means a new PVC plus a data copy
(`docs/guides/storage-management.md` §PVC immutability).

## Partitioning by workload (how isolation works)

Isolation is the mount, and **managers and consumers are partitioned
 differently** — this is measured, not stylistic:

1. One PVC (`qbittorrent-data`, bound through StorageClass
   `longhorn-media-retain`, xfs + Retain) mounted via `existingClaim`.
2. **Library managers and the torrent plane mount the WHOLE claim at `/data`,
   with no `subPath`** — qBittorrent, Radarr, Lidarr. A `subPath` is a separate
   filesystem view, so `link(2)` across `torrents/complete` → `media/<kind>`
   returns `EXDEV`, the import silently degrades into a 2× copy and the seeded
   torrent is left orphaned. Nothing errors; the seed just stops matching.
   Verificado por efecto: dentro del pod, un hardlink entre `/data/torrents/complete`
   y `/data/media/music` da el mismo `stat -c %d` y el **mismo inodo**, con link
   count 2 (`odd/tasks/lidarr-deployment.md`, L16). Repetir ese probe es la
   verificación de cualquier cambio de storage.
3. **Consumers MAY mount a subpath read-only**, because a reader never
   hardlinks: Navidrome mounts `media/music` at `/music` with `readOnly: true`,
   so it never sees `comics/` — the path is not in its filesystem at all.
4. The single shared namespace (L0.5) plus UID:GID `568:568` + `fsGroup` +
   `umask 002` and per-namespace CNPs complete the isolation.

## Layout

```text
/data/torrents/{complete,incomplete}
/data/media/{movies,tv,anime,music,books,comics,manga,audiobooks}
```

- Writers (qBit, *arr): RW on what they own.
- Consumers (Jellyfin, Navidrome): RO on their subtree only.
- What is never backed up offsite: everything under `athanor-media`
  (re-downloadable per ADR-047). Snapshots + RecurringJobs cover retention.

## Capacity (single node)

- PVC `qbittorrent-data`: 250Gi (5 manual movies + first paid-burst headroom).
- `/home`: 810GB total, 61% used as of 2026-11-04 (~290Gi free).
  Backing bind-mount `/home/.system/longhorn` → `/var/lib/longhorn` (ADR-012).
- Budget envelope: `docs/conventions/hardware-limits.md` (≤8000m CPU /
  ≤28Gi RAM for workloads).

## Decided L0.5 (2026-11-10, operator)

Single `media` namespace for the whole family (qBit + Prowlarr + *arr +
consumers). Forced by what is already decided: the single PVC is RWO and
namespaced, no pod from another namespace can mount it, and without the same
filesystem there are no hardlinks. Partition is by **mount shape** (whole
claim for managers, read-only subpath for consumers) plus `readOnly`, never by
namespace. Consequence: `qbittorrent-data` migrates
`qbittorrent` → `media` (greenfield recreate, no data to nurse) together
with adoption (`production/` + aggregator + RecurringJob) on a new post-L0.5
branch.

## Open (not decided here)

- **L0.5**: single `media` namespace vs per-app namespaces sharing `/data`
  (a PVC cannot be mounted cross-namespace; this decision forces the answer
  before Radarr/Jellyfin). Options and recommendation live in the session
  notes; the decision lands here once taken.
- Optional future tuning: `disableRevisionCounter: "true"` copied from
  `longhorn-strict-local` (needs a new PVC; measure first, it is unmeasured
  today).

## References

- `odd/tasks/arr-stack-first-deployment.md` (constraints 1–4, 6)
- `docs/guides/storage-management.md` (Q2e same-filesystem, §5.1 sizing)
- `docs/adr/012-longhorn-storage-bind-mount.md`
- `docs/adr/047-rustfs-s3-buckets-naming-convention.md`
- `docs/adr/104-cnpg-class-governance-backup-ownership.md`
- `docs/adr/108-snapshot-lanes-csi-vs-longhorn-scheduler.md`
- `apps/media/qbittorrent/base/storage/pvc-data.yaml`
