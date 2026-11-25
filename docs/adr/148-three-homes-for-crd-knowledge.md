# ADR-148: Three Homes for CRD Knowledge

## Status

Accepted

- **Date:** 2026-11-25
- **Deciders:** Aner
- **Technical Domain:** GitOps & Repository

## Context

The repo carries several answers to "how do we know what a CRD looks like", grown
at different times and never reconciled:

- `schemas/<group>/<kind>_<version>.json` — 42 generated files across 16 groups,
  consumed by `scripts/validate-kubeconform.sh` with no remote fallback, watched by
  `scripts/check-schema-coverage.sh`, fused into one `pr-gate` job.
- Per-skill snippets in `.agents/skills/*/assets/*.json`, mandated by
  `docs/conventions/skill-snippet-assets.md`, which also declares the 891-line
  `.opencode/skills/_shared/snippets.md` deprecated and due for deletion.
- Prose contracts in `docs/conventions/kinds/` (2 kinds) plus two out-of-tree
  families (`design-cilium-policy/references/`, `docs/conventions/vm-crd-standard.md`).
- Three upstream-vendored skills shipping `assets/schemas/*.fields.txt` field
  indexes, already drifted: one cites a file its own set does not contain.

A fourth answer was proposed: recreate the pre-agent habit of a hand-written
directory of JSON snippet files, one per CRD, serving as both boilerplate source
and structured contract record. It deserves an explicit verdict rather than another
year of drift, because the duplicate answers have already produced three of the four
defects below.

Measured facts that bound the decision:

- `schemas/velero.io/` contains exactly one schema, `schedule_v1.json`, because
  `Schedule` is the only Velero CR the repo renders; `Backup`, `Restore` and
  `PodVolumeBackup` are created at runtime and correctly have none.
- `.yamlls.json` is tracked in git and points at absolute `file:///home/aner/.config/nvim/...`
  paths — a machine-local artefact committed to a shared repo.
- `docs/conventions/verifier-registry.md:32` states the limit of any vendored
  schema: "It cannot prove the schema matches the live CRD — a stale vendored
  schema passes."
- ADR-065 §2 already requires runtime lookup over vendored snapshots for charts.
- VictoriaMetrics CRDs are schemaless, so `kubectl explain` reports "field does not
  exist" for fields that work (`odd/tasks/victoriametrics-foundation.md:548`).

## Decision

1. **CRD knowledge has exactly three homes, each with one consumer.** Machine field
   truth → generated `schemas/**`. Authoring moat → per-skill `assets/`. Human
   contract → prose under `docs/conventions/kinds/`. A fourth home is not created.
2. **A hand-maintained repo-wide schema or snippet directory is rejected.** Its two
   original jobs are already served by a generator with a gate and by per-skill
   assets; a third copy would be a snapshot with no consumer and no regeneration
   path.
3. **`schemas/**` stays generated-only, and its contract is "every rendered
   `(group, kind, version)`"**, never "every CRD in the cluster". The Velero case is
   the reference: one schema because one kind is rendered. Exceptions are recorded
   in `check-schema-coverage.sh`, never silenced.
4. **Snippets are per-skill.** `skill-snippet-assets.md` stands as written; the
   deprecated `_shared/snippets.md` is deleted in a follow-up slice, not migrated
   into a new directory.
5. **The human contract is prose per kind**, under `docs/conventions/kinds/`, and it
   **points** at the vendored schema for field truth instead of restating fields. It
   carries no generated content.
6. **Order of authority when sources disagree:** the vendored schema wins on
   *shape*; `kubectl apply --dry-run=server` wins on *behaviour*; the ADR wins on
   *policy*. `kubectl explain` alone is not accepted as a source, because schemaless
   CRDs make it lie.
7. **Machine-local artefacts are not committed.** Editor configuration lives
   outside the repo; a tracked file pointing into `$HOME` is a defect to remove, not
   a convenience to keep.
8. **Vendored upstream content is reported, not patched.** The drifted
   `assets/schemas/*.fields.txt` indexes come from `ghcr.io/fluxcd/agent-skills`;
   the fix belongs upstream.

## Considered Options

| Option | Verdict | Why |
| --- | --- | --- |
| Three homes as decided | **Accept** | Each artefact has one producer and one consumer; nothing is maintained twice |
| Recreate a hand-written repo-wide JSON snippet/schema directory | **Reject** | Duplicates a generator, competes with runtime lookup (ADR-065 §2), and has no defensible scope: "every CRD in the cluster" is not what CI renders and not a closed set |
| Extend `schemas/**` into the documentation record (hand-add prose there) | **Reject** | Mixes generated and authored content in one tree, so a regeneration step silently destroys documentation |
| Move all contracts into skills (`design-cilium-policy` style) | **Reject as the general case** | Skills are loaded per task; a contract that only appears when one skill fires is invisible in review. `kinds/` is the review-visible home; Cilium and VM keep their existing locations because their contracts are already coupled to authoring |
| Keep the drift and add no rule | **Reject** | Four defects measured; the duplicate-index case proves the drift is not hypothetical |

## Consequences

### Positive

- One question, one place: "what does this field accept" → `schemas/`; "what do we
  always do with this kind" → `kinds/`; "give me the skeleton" → the owning skill.
- No new snapshot to rot, and the existing one keeps its single consumer.
- The gap that actually costs time — a missing contract for CNPG, ESO, cert-manager,
  trust-manager, Longhorn and the Flux toolkits — becomes visible and bounded
  instead of being masked by a snippet directory that looks like documentation.
- `schemas/velero.io/`'s single file is now explained in the record, so nobody
  "fixes" it by vendoring thirteen unused schemas.

### Negative / Trade-offs

- **More files, not fewer.** Closing the contract gap means roughly a dozen short
  prose files; that is a real cost, deliberately deferred to per-family slices.
- **Two authorities must be cited per kind** (schema for shape, dry-run for
  behaviour), which is more typing than one vendored snapshot would be.
- **The rejects leave debris**: `.yamlls.json` stays until a follow-up removes it,
  `_shared/snippets.md` stays until its slice lands, and the upstream `.fields.txt`
  drift stays until it is reported. This ADR records them; it does not clean them.
- **Not verifiable by a test.** No script can prove "the contract doc is good".
  Coverage of *existence* is checkable (a kind rendered with no doc is a review
  finding); quality is not.

## Revisit triggers

- The `flux-schema` cutover replaces kubeconform's hermetic schema set for Flux
  kinds — then `schemas/` shrinks and the split between the two validators must be
  re-decided (`odd/tasks/flux-schema-migration-pilot.md` records that the harness
  landed while the cutover did not).
- CRD schemas become available from a registry at validation time with the same
  determinism as the vendored tree — `schemas/` could then go entirely, and
  `docs/til/2026-11-01-ci-setup-resolving-not-downloading.md` is the argument that
  must be answered first.
- A kind contract outgrows prose (generated tables, per-version rules) — then it
  becomes a generated artefact with a generator, not a hand-written file here.
- The upstream Flux agent-skills ship a corrected field index — re-evaluate whether
  the three vendored copies are still worth carrying.

## Related ADRs

- [ADR-065](065-retire-vendored-upstream-values.md) (runtime lookup over vendored values; the same reasoning applied to charts)
- [ADR-113](113-chart-vehicle-default.md) (chart vehicle default; the snippets in `app-template-workload` and `helmrelease-baseline` encode it)
- [ADR-147](147-single-writer-backup-repository.md) (the Velero plane this review was re-run against)
- [ADR-122](122-l7-dns-egress-standard.md) (the egress policy a ported `cnp-schema.md` snapshot must not be read as overriding)

## References

- `docs/research/crd-knowledge-homes.md` — the archaeology and the four measured defects
- `docs/conventions/skill-snippet-assets.md` — per-skill snippet rule
- `docs/conventions/kinds/README.md` — the prose home and its coverage rule
- `scripts/validate-kubeconform.sh`, `scripts/check-schema-coverage.sh`, `scripts/vendor-crd-schemas.sh`
- `odd/tasks/vendor-crd-schemas.md`, `odd/tasks/ci-hermetic-schemas.md`, `odd/tasks/flux-schema-migration-pilot.md`
