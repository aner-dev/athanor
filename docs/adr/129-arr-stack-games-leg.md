# ADR-129: The arr-stack Games Leg — DAT-First Acquisition, One Read-Only Reader, No New Volume, a Fourth Lifecycle Class

- **Status:** Superseded by ADR-139
- **Date:** 2026-11-17
- **Deciders:** Aner
- **Technical Domain:** arr-stack media — acquisition, storage, lifecycle

## Context

Every arr-stack leg so far is the same four-joint shape: a source admitted
through Prowlarr, an `*arr` manager that writes `media/<kind>` on the single
shared volume, a reader that mounts its own subtree `readOnly`, and a backup
class (`docs/guides/arr-stack-standards.md` L0, L2, L3a, L3b). The games leg
does not fit those joints, and each force below is recorded elsewhere — this
section cites it rather than re-arguing it:

- **Acquisition has no `*arr` and no Prowlarr consumer.** Prowlarr has no
  games application type, so an admitted games indexer has nothing to sync
  to downstream; and most games trackers have no `indexer-definition` in the
  only sanctioned source of domains, which is a gate failure (G1), not a
  taste (`docs/research/videogames-lane.md` §5.1, §5.3;
  `docs/guides/arr-stack-standards.md` L3c).
- **A scene repack carries no manifest**, so a study corpus built from one
  cannot prove itself (`docs/research/videogames-lane.md` §5.2).
- **Metadata ownership decides who may write.** Cinema already decided that
  the knowledge layer lives outside the library
  (`apps/media/radarr/base/README.md:87-91`); for games the same line
  separates a renewable cache from an irreplaceable asset
  (`docs/research/videogames-lane.md` §3).
- **The volume and namespace invariants are already binding and unchanged**:
  one shared `/data` (`docs/adr/114-arr-stack-media-storage.md`), one
  `media` namespace at `enforce: privileged`
  (`docs/adr/117-media-capability-class-pss.md`).
- **Not every byte of this leg is re-acquirable**, while
  `docs/adr/047-rustfs-s3-buckets-naming-convention.md` classified arr-stack
  media as scraped/automated with no offsite backup needed.

No games workload is deployed by the slice that produced this record
(`odd/tasks/arr-stack-videogames.md`, Scope); the record governs the shape
authoring follows until a writer and a reader exist.

## Decision

**Status note.** `Proposed`, not `Accepted`: ADR-053 §1 ties `Accepted` to a
decision that is implemented or scheduled for implementation, and this
slice's scope excludes the deployment. The three nearest precedents for a
decided-but-undeployed media decision (ADR-114, ADR-117, ADR-121) sit at
`Proposed` for the same reason, so this record does not claim a status the
convention reserves. It flips when a DAT writer or RomM reconciles.

### 1. Acquisition is DAT-first, not tracker-first

A DAT is a published manifest — filename, size and checksum per file —
verified by CRC32+size (`docs/research/videogames-lane.md` §5.2;
`docs/guides/arr-stack-standards.md` L3c). Verification is deterministic and
repeatable, so the primary lane is CronJob-shaped: no ratio, no invite, no
seeding, and the corpus is provable because presence and absence are both
falsifiable. The DAT is also the budget — summing the manifest costs one
pass and needs no download (`docs/research/videogames-storage-budget.md`
§5).

**Rejected: tracker-first.** Three independent reasons, any one sufficient
(`docs/guides/arr-stack-standards.md` L3c): most games trackers have no
admitted `indexer-definition` (G1); Prowlarr has no games application type
(`docs/research/videogames-lane.md` §5.1, PR #2725 open), so nothing syncs
downstream; and a scene repack carries no manifest, so a study corpus cannot
prove itself. A tracker remains a *fallback that imports into the library*,
never the authority.

### 2. RomM is a read-only consumer; the DAT manager is the only writer of `media/games`

The leg takes the music mold, not the movies mold: there the tag writer is
external and the reader reads read-only
(`docs/guides/arr-stack-standards.md` L3b, L3c). The DAT manager verifies by
hash and writes; RomM mounts `media/games` as a consumer
(`docs/guides/arr-stack-topology.md` §Pata videojuegos).

**Rejected: RomM as writer.** It would put an irreplaceable asset — curated
critique, saves — inside a re-scrapable cache, the same error
`apps/media/radarr/base/README.md:87-91` already forbids for cinema. RomM
owns P0+P1 (identity and bibliography) as a renewable cache that is
re-derivable; the vault owns critique and reception
(`docs/research/videogames-lane.md` §3).

### 3. No separate PVC and no separate namespace for this leg

Games is a fourth `kind` on the existing volume — `media/games`, with the
platform directory at depth 3 fixed by the reader, never by the taxonomy
(`docs/guides/arr-stack-topology.md` §Pata videojuegos).

**Rejected: an own `games-data` PVC and an own namespace.** ADR-114 forbids
splitting the filesystem, and a RWO claim does not cross namespaces, so the
tracker fallback would pay the 2× copy the single-volume invariant exists to
avoid (`docs/guides/arr-stack-standards.md` L0,
`docs/adr/114-arr-stack-media-storage.md` Considered Options).

### 4. A fourth lifecycle class: `irreplaceable`

Save-states, BIOS/firmware and stateful app DBs are not re-acquirable. They
carry Retain + snapshots **and** the `athanor-vault` lane (ADR-047 defines that bucket
as strict-offsite and immutable; `athanor-backups` is high-rotation system dumps and is
the wrong home for a save-state), while `media/games` itself
stays Retain + snapshots under a RecurringJob group `games`
(`docs/guides/arr-stack-topology.md` §Pata videojuegos,
`docs/guides/arr-stack-standards.md` L0). Precedent:
`odd/tasks/audiobook-engine.md:14` and ADR-121.

**Rejected: one re-downloadable class for the whole leg.** That is exactly
the assumption under which an agent deletes a save-state and cannot get it
back; "re-downloadable" is a property of the dataset, not of the mount.

## What This Record Changes in Prior Decisions

No ADR is superseded: no status line in `docs/adr/` flips and no existing
Context, Decision or Consequences text is edited (ADR-053 §2, §3). Two
previously decided invariants do change, and this table states exactly what
and how.

| Prior decision | What changes | Kind |
|---|---|---|
| ADR-047, taxonomy item 3 `athanor-media` — "Scraped/automated media (Arr stack, …) … no offsite backup needed" | The re-downloadable premise stops covering the whole family: a fourth class, `irreplaceable`, is not re-acquirable and therefore carries Retain + snapshots **and** the `athanor-vault` lane. The bucket taxonomy, its access isolation and "no offsite for the rest" stand unchanged. | **Narrows ADR-047**; it stays `Accepted` |
| ADR-121 (audiobook engine), whose Context records the irreplaceable case as a named one-off | Promoted to a class: the audiobook library becomes one member of `irreplaceable` instead of an exception. ADR-121's engine Decision (Audiobookshelf, audioserve rejected) stands unchanged. | **Generalises ADR-121**; it stays `Proposed` |
| The family-wide acquisition invariant "Prowlarr is the SSOT of trackers" (`docs/guides/arr-stack-standards.md` L2) | Scoped to the legs BitTorrent can carry: this leg's primary lane is a DAT manifest and Prowlarr does not participate — the tracker firewall is scoped to BitTorrent sources Prowlarr can query, which puts a DAT lane outside it (`docs/research/videogames-lane.md` §5.3). No ADR records that invariant, so nothing is superseded in this directory. | **Narrows L2** to BitTorrent-shaped legs |
| ADR-114 (single shared `/data`, no per-type or per-namespace split) and ADR-117 (`media` at `enforce: privileged`, capability-class) | Applied, not changed: one more media kind on the same volume, one more occupant of the same namespace. | **Reaffirms** |
| The family deploy order `data → torrent-plane → prowlarr → manager → reader` (`docs/guides/arr-stack-standards.md`, Order of slices) | Inverted for this leg only — see the ordering consequence below. | **Inverts for one leg** |

## Consequences

### Positive

- The leg is expressible in this repo's shape — a CronJob writer, an
  app-template reader (`docs/adr/113-chart-vehicle-default.md`), one ESO
  payload — instead of an appliance OS that owns the machine
  (`docs/research/videogames-lane.md` §3).
- A hash-verified corpus makes gaps measurable rather than felt, which is
  the only form a study corpus can be audited in
  (`docs/research/videogames-lane.md` §5.2).
- No new claim and no new namespace keeps ADR-114's blast-radius rationale
  intact and adds nothing to label, snapshot, quota or gate.
- The `irreplaceable` class names a case the lifecycle rule previously lost:
  a save-state is not a re-download.

### Negative

- RomM is a web app with an OIDC surface and a stateful DB: the leg's first
  occupant that is a *server*, not a scoped CLI (see Risks).
- The tracker fallback stays manual: with no Prowlarr games application type
  there is no downstream sync, so a fallback acquisition is a hand operation
  (`docs/research/videogames-lane.md` §5.1).
- The leg cannot ship canon-sized and generation-sized at once: 271 GB is
  measured available and 400 GB is a hypothesis above it
  (`docs/research/videogames-storage-budget.md` §6).

### Ordering consequence

Every other leg deploys tooling before library. This one is inverted:
**corpus first, reader second.** The DAT writer and a verified library exist
before RomM, because a reader deployed against an unverified library yields
an empty catalogue with rich metadata — the outcome the intent explicitly
prohibits (`docs/guides/arr-stack-intent.md` §3;
`docs/guides/arr-stack-standards.md` L3c, Order of slices).

### Risks

- **RomM enters a namespace whose PSS is `enforce: privileged`**
  (`docs/adr/117-media-capability-class-pss.md`). The level is a ceiling, not
  a grant: the mitigation is an explicit `securityContext` — `drop: [ALL]`,
  no added capabilities, `allowPrivilegeEscalation: false`, explicit seccomp
  — plus the pre-merge CI gate scoped to `apps/media/`
  (ADR-117 §1 C4/C5, §3), **never a runtime policy engine**, which this repo
  does not have by explicit non-goal. Residual: a container inside its caps
  still reaches every peer its CNP allows (ADR-117 §1).
- **The DAT writer is tooling this repo has never run.** Nothing verifies it
  until the first CronJob lands; the leg's determinism is an argument, not
  yet a measurement.
- **RomM's export contract is version-sensitive.** The "cache, not owner"
  claim depends on `gamelist.xml` export and re-scrape behaviour that the
  project has already changed once (`docs/research/videogames-lane.md` §8).
- **`irreplaceable` is a per-dataset judgement, not a filesystem
  property.** Misclassifying a dataset as re-acquirable re-opens exactly the
  deletion this record closes.
- **BIOS and firmware are named, never stored in the library**
  (`docs/guides/arr-stack-topology.md` §Pata videojuegos): the corpus is
  verifiable, its emulation prerequisites are not part of it.

## Related ADRs

- **Narrows:** [ADR-047](047-rustfs-s3-buckets-naming-convention.md) —
  `athanor-media`'s "no offsite backup needed" premise; taxonomy survives.
- **Generalises:** [ADR-121](121-audiobook-engine-choice.md) — the
  irreplaceable case becomes a class; engine Decision unchanged.
- **Reaffirms:** [ADR-114](114-arr-stack-media-storage.md) (single `/data`,
  no per-type split) and
  [ADR-117](117-media-capability-class-pss.md) (privileged `media`, CI gate
  substitutes admission).
- [ADR-120](120-workload-rbac-resource-floor.md) — the new occupant lands
  with the RBAC floor, quota and limit range (C1/C3).
- [ADR-108](108-snapshot-lanes-csi-vs-longhorn-scheduler.md) — snapshot lanes
  for the scheduled retention half.
- [ADR-082](082-velero-kopia-backup-plane.md) — the offsite file-backup plane
  the `irreplaceable` class is routed to.
- [ADR-113](113-chart-vehicle-default.md) — chart vehicle for the reader.
- [ADR-098](098-helm-managed-pvc-lifecycle-keep.md) — claim lifecycle `keep`.

## References

- `odd/tasks/arr-stack-videogames.md` — specs S9 (topology) and S10
  (documentation depth); log entries L6 (mold) and L7 (lifecycle class).
- `docs/research/videogames-lane.md` — engines, acquisition gate, model.
- `docs/research/videogames-storage-budget.md` — measured availability and
  the manifest-as-budget rule.
- `docs/guides/arr-stack-standards.md` — L0 invariants, L3c games leg, order
  of slices.
- `docs/guides/arr-stack-topology.md` — `/data` layout and the games section.
- `apps/media/radarr/base/README.md:87-91` — knowledge is not library.
- `odd/tasks/audiobook-engine.md:14` — the irreplaceable precedent.
