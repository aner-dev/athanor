# ADR-054: ADR Audit and Enforcement Standard

**Superseded by:** [ADR-055](055-adr-governance-standard.md)

## Context

The `docs/adr/` directory contains 54 Architecture Decision Records spanning from January 2026 to September 2026. Of these, 52 are populated and 2 are empty. This collection has grown organically without a formalized enforcement standard beyond ADR-053, resulting in structural defects such as duplicated numbers, empty files, title/filename mismatches, missing status lines, and broken supersession links. ADR-053 established the lifecycle and status standard but does not address these mechanical audit requirements.

## Decision

Define the rules that fill the gaps in ADR-053 and make the ADR directory auditable via mechanical checklists. These rules cover status format, duplicated numbers, empty files, title/filename mismatches, and provide a runnable audit checklist.

## Consequences

### Positive

- Mechanical audit checklist enables automated validation of ADR directory integrity.
- Clear rules for handling duplicated numbers, empty files, and title mismatches reduce reviewer cognitive load.
- New ADRs (054+) enforce a single mandatory status format, improving navigability at a glance.

### Negative / Trade-offs

- Manual enforcement: There is no automated validator running in CI. Consistency depends on discipline during authoring and review.
- Retroactive cleanup required: The 52 existing ADRs will need to be audited and, where necessary, have their status lines and metadata updated to conform to these rules. This is a one-time cost.
- Status alone is not a quality signal: An `Accepted` ADR is not necessarily a good decision. The standard governs lifecycle, not correctness.

### Tech Debt

The following tech debt was discovered during the audit of the 54 ADR files:

- **Duplicated numbers**: `013` appears as both `013-ip-pools.md` and `013-network-segmentation-strategy.md`
- **Empty files**: `002-local-path-as-storage-provisioner.md`, `013-ip-pools.md` are 0 bytes
- **Title anomalies**: Exactly 27 files have title-number drift or missing ADR-NNN prefix:
  - 2 empty files with no title
  - 15 files with title-number drift
  - 7 files with heading format/missing-number
  - 3 files with no usable heading (`004-*`, `005-*`, `007-*`)
- **Missing status**: Exactly 5 files lack a status line: `002`, `004`, `010`, `013-ip-pools`, `016`
- **Broken supersession claims**: `047` claims `Supersedes: ADR-034` but `034` has no back-reference (broken pair → tech debt)
- **Legacy title separator**: 28 files use the cosmetic `# ADR [0-9]` format (overlaps the anomaly list)

## Related ADRs

- **Complements: ADR-053** (ADR Lifecycle and Status Standard)

---