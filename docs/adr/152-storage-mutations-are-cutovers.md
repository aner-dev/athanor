# ADR-152: Storage Mutations Are Cutovers

## Status

Accepted

- **Date:** 2026-11-25
- **Deciders:** Aner
- **Technical Domain:** Storage
- **Related:** ADR-098 (Helm-managed PVC lifecycle, `keep` mandatory), ADR-145 (one strict-local class), ADR-023 superseded, ADR-148 (authority order for kind knowledge), ADR-047 (bucket taxonomy)

## Context

A `PersistentVolumeClaim` exposes almost nothing mutable: `storageClassName`,
`accessModes`, `volumeMode`, `selector`, `dataSource` and `volumeName` are fixed once
created, and `resources.requests.storage` only grows, and only where the class sets
`allowVolumeExpansion: true` (the five `longhorn-*` classes here; neither
`local-path-*` class). There is no shrink, at all.

`docs/conventions/storage-pvc-lifecycle.md` (ADR-098) already governs the **accidental**
path: a Helm prune deleting a claim, the `keep` audit, the resource-set diff, the freeze
rule. It says nothing about the **deliberate** path, which the coverage census forced:
five Longhorn recurring-job groups run daily and protect nothing, because their PVCs are
chart-created and cannot be labelled from Git; the durable fix is to own those claims as
manifests, and every one of those moves is a cutover.

The cluster now has the primitives and has never used them together:
`snapshot-controller` runs (1/1) and both `VolumeSnapshotClass` objects exist with real
`readyToUse` snapshots, but **`dataSource` appears nowhere in the repo** — nobody has
created a claim *from* a snapshot. Meanwhile every agent that touches storage
re-derives the procedure, and the failure mode of getting it wrong is a quietly empty
volume behind a `Bound` claim and a `Running` pod.

## Decision

1. **No in-place mutation of a field the API marks immutable.** Changing class, access
   mode or volume mode is a **cutover**: new claim beside the old, copy, verify, switch,
   soak, delete. `kubectl edit pvc` and hand patches are forbidden for these fields.
2. **Labels and annotations are the only free mutation.** Because the Longhorn
   recurring-job group is a PVC label, "protect this volume" is often a relabel and not a
   migration. A hand-labelled Longhorn Volume CR is an allowed **stopgap**, never the
   record — the durable fix is a claim the repo owns.
3. **The sequence is normative:** snapshot first → new claim beside the old →
   **byte verification plus an application-level check** → quiesce → switch through Git →
   soak one reconcile and one backup cycle → delete the old claim (and its PV, and the
   Longhorn volume, in that order). Reordering is not a variation, it is the defect.
4. **A cutover without a snapshot is not allowed** where the class supports one
   (`longhorn-*`). For `local-path-*`, the copy happens with the consumer quiesced and
   that limitation is stated in the plan rather than discovered.
5. **"Pod Running" is not verification.** Proof is a byte comparison between old and new
   plus the application's own integrity check; the binding check after the switch names
   the **expected** PV. A young PVC after a storage change is a red flag.
6. **The old claim is deleted last**, after the new one carries writes. Two live claims
   for one logical volume is a second source of truth, not a safety net.
7. **`dataSource` restore is unproven here and is treated as such.** The first cutover
   that uses it must prove it and record the result; the fallback is a copy Job with the
   consumer quiesced, not improvisation on live data. The procedure lives in
   `.agents/skills/pvc-mutation/SKILL.md` so it is executed the same way twice.

## Considered Options

| Option | Verdict | Why |
| --- | --- | --- |
| Cutover contract (chosen) | **Accept** | The only sequence that makes an empty-but-`Bound` outcome detectable; the primitives (snapshot, clone, expansion) already exist |
| In-place mutation wherever the API allows | **Accept, narrowly** | Labels, annotations, and growth with `allowVolumeExpansion`. Nothing else |
| Delete and recreate with the same name | **Reject** | Produces a different volume under a familiar name; the old bytes are stranded behind a `Released` PV and the app mounts emptiness without erroring |
| Hand-label the Longhorn Volume object and stop there | **Reject as the end state** | Instant protection, permanent drift: nothing in Git records that the group is what protects the volume, so the next audit reads it as unreplicated |
| Rebuild the volume from the application (re-ingest, replay) | **Accept only when the data is `reconstructible`** | For canonical bytes it is data loss with extra steps; the recoverability taxonomy decides |

## Consequences

### Positive

- The five no-op Longhorn groups have a legal path that does not require losing data,
  and the same procedure covers class moves, resizes and the chart→Git ownership move.
- The empty-remount failure mode has a named detection point (byte comparison + expected
  PV) instead of relying on someone noticing.
- Agents stop improvising: one skill, one convention, one sequence.

### Negative / Trade-offs

- **Every cutover costs downtime.** The consumer must be quiesced, so a single-node
  cluster cannot avoid a maintenance window per volume. Recreate-strategy workloads
  already behave this way; `RollingUpdate` workloads still lose the service during the
  switch.
- **The sequence is slower than the tempting shortcut**, and the shortcut works often
  enough to be re-learned the hard way.
- **`dataSource` is a paper claim until exercised.** The first real use may fail, and
  the documented fallback exists because of that.
- **Not enforceable by a checker.** A script can catch a `Delete` reclaim policy on a
  canonical claim, but "the copy was verified" is a human evidence line; the review is
  the gate.

## Revisit triggers

- The first `dataSource` cutover succeeds — promote it from unproven to the default step
  and remove the fallback caveat.
- Kubernetes ships in-place class or shrink semantics (or `VolumeAttributesClass` grows
  beyond IOPS/throughput) — re-read this ADR before refusing the operation.
- Longhorn gains a first-class volume-migration API — the copy-and-verify step gets
  shorter, the ordering does not.
- A cutover loses data — the sequence is not the suspect first; the *verification* step
  is. Reopen with the evidence, not with a looser rule.

## References

- `docs/conventions/storage-pvc-lifecycle.md` §"Deliberate mutation: the cutover contract" — the normative checklist this decision produces
- `.agents/skills/pvc-mutation/SKILL.md` — the agent-facing procedure
- `docs/research/storage-recoverability-taxonomy.md` — why `reconstructible` may be rebuilt and `canonical` may not
- Measured 2026-11-25: `snapshot-controller` 1/1 in `longhorn-system`; `longhorn-snap` and `longhorn-bak` classes exist; `readyToUse` snapshots exist under `media/romm-data-bak-*`; `dataSource` used nowhere in the repo
