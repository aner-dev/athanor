# ADR-055: ADR Governance Standard

## Status

**Proposed**

- **Date:** 2026-10-03
- **Deciders:** Aner
- **Technical Domain:** Documentation Governance
- **Supersedes:** [ADR-054](054-adr-audit-and-enforcement-standard.md)

## Context

ADR-053 (ADR Lifecycle and Status Standard) defines the valid statuses, append-only history, bidirectional supersession, and filename-wins numbering for this directory. It is valid governance and is unchanged by this record.

ADR-054 (ADR Audit and Enforcement Standard) attempted to extend that governance, but failed in two ways. First, a category error: it embedded mutable audit debt (duplicated numbers, empty files, title drift, broken links) inside an immutable standard file, so the norm and the debt it describes age together. Second, a bootstrap failure: it carries no Status line of its own, so it never satisfied the lifecycle standard it referenced.

Without an explicit separation rule, every future audit will repeat the same mistake: writing point-in-time findings into a timeless norm. This record closes that gap with normative rules only. Audit findings and debt detail live elsewhere, in a dated versioned report — not in this file.

## Decision

Adopt the following governance for all Architecture Decision Records in this repository. ADR-053 remains the lifecycle authority; this record resolves the ADR-054 failure and locks the supporting rules.

1. **Confirm ADR-053 as the valid lifecycle governance.** The four statuses, append-only history, bidirectional supersession, and filename-NNN-canonical numbering in ADR-053 govern every ADR. Nothing in this record weakens or restates that lifecycle.
2. **Retain ADR-054 as history, superseded by this record.** Do not delete ADR-054 and do not rewrite its Context, Decision, or Consequences. Its only change is the status flip to `Superseded by ADR-055`, which records the reason: mutable debt inside an immutable standard, plus a missing Status line of its own.
3. **Separate norms from findings.** Standard files state immutable norms. Audit debt lives exclusively in a dated, versioned audit report. Never embed debt tables, file-by-file findings, or cleanup checklists in a standard file.
4. **Lock ADR metadata.** Every ADR file carries the mandatory fields `Title + Status + Date + Context + Decision + Consequences`; the recommended fields `Deciders + Technical Domain`; and, only when applicable, the conditional fields `Supersedes + Related ADRs + Last Reviewed`. Write no YAML frontmatter or tags in ADR files — thematic grouping lives in `Technical Domain + INDEX.md`. (Machine dispatch may use frontmatter in skills; ADRs are read by humans.)
5. **Treat files as SSOT and INDEX.md as a verified cache.** The ADR files are the source of truth. `docs/adr/INDEX.md` mirrors them and is updated atomically: file row, status line, and chain section change together, never separately.

| Class | Fields |
|-------|--------|
| Mandatory | Title, Status, Date, Context, Decision, Consequences |
| Recommended | Deciders, Technical Domain |
| Conditional (only when applicable) | Supersedes, Related ADRs, Last Reviewed |

## Consequences

### Positive

- **One lifecycle authority:** ADR-053 is unambiguous as the single lifecycle governance; readers stop choosing between competing standards.
- **Category error closed:** Norms stay timeless while debt ages in a dated report that can be re-issued without touching governance.
- **Self-describing failure:** ADR-054 remains readable as history, with its supersession line explaining exactly why it was replaced.
- **Mechanical metadata:** The mandatory/recommended/conditional lock makes completeness checkable at a glance, with no parsers or frontmatter.
- **Cache discipline:** Atomic INDEX.md updates keep the index a faithful mirror instead of a second, drifting source of truth.

### Negative / Trade-offs

- **Two-step audit workflow:** Every audit now produces two artifacts (status flips plus a separate dated report) instead of one edited file. This is deliberate overhead.
- **Manual enforcement:** As with ADR-053, there is no automated validator yet. Consistency depends on discipline during authoring and review.

## Related ADRs

- **Supersedes:** [ADR-054](054-adr-audit-and-enforcement-standard.md)
- **Complements:** [ADR-053](053-adr-lifecycle-standard.md)
