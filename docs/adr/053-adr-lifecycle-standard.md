# ADR-053: ADR Lifecycle and Status Standard

- **Status:** Accepted
- **Date:** 2026-09-29
- **Deciders:** Aner
- **Technical Domain:** Documentation Governance

---

## Context and Problem Statement

The `docs/adr/` directory contains 52 Architecture Decision Records spanning from January 2026 to September 2026. This collection has grown organically without a formalized lifecycle standard governing:

1. **Status vocabulary:** Which status values are valid, and what each means.
2. **Supersession semantics:** How to mark an ADR as replaced, and how to link the old and new records bidirectionally.
3. **Immutability policy:** Whether accepted ADRs can be edited, and under what conditions.
4. **Obsolescence handling:** What to do when a decision no longer applies but no replacement exists.

Without a standard, individual ADRs use inconsistent status formatting (`Status: Accepted`, `# Status`, `**Status:**`), and some decisions that have been effectively reversed remain marked as `Accepted`. This creates cognitive friction for future readers (including "future me") who cannot quickly determine which decisions are load-bearing and which are historical artifacts.

The goal is to establish a **lightweight, enforceable standard** that makes the ADR directory navigable and self-documenting at a glance.

---

## Decision Drivers

- **Navigability:** A reader should be able to determine an ADR's current relevance in under 5 seconds.
- **Historical Integrity:** Decisions must never be deleted; the record of *what was true and when* is more valuable than tidiness.
- **Cross-reference clarity:** Supersession relationships must be bidirectional and explicit.
- **Minimal overhead:** The standard should not require tooling, YAML parsers, or external dependencies. Plain Markdown is sufficient.
- **Consistency with industry practice:** Align with the widely adopted Nygard template and the status vocabulary used by mature ADR ecosystems [citation:2][citation:9][citation:14].

---

## Decision

I adopt the following **ADR Lifecycle and Status Standard** for all Architecture Decision Records in this repository.

### 1. Valid Status Values

Every ADR must declare exactly one of the following statuses in a `## Status` section (or as a `**Status:**` line directly under the title):

| Status | Meaning | When to Use |
| :--- | :--- | :--- |
| **Proposed** | Under discussion, not yet binding. | When drafting an ADR for review. |
| **Accepted** | Active and authoritative. The decision governs the architecture. | When a decision is finalized and implemented (or scheduled for implementation). |
| **Deprecated** | No longer applicable, but no replacement exists. | When the context that motivated the decision has evaporated. |
| **Superseded by ADR-NNN** | Replaced by a newer ADR. | When a decision is reversed or refined by a subsequent ADR. |

**No other status values are valid.** Terms like "Rejected," "On Hold," or "Draft" are not used. If an ADR is rejected before acceptance, it is deleted (since it was never load-bearing). If an ADR is on hold, it remains `Proposed`.

### 2. Supersession Semantics

When a decision changes:

1. **Write a new ADR** with the next available number. Do **not** edit the old ADR's decision.
2. In the **new ADR**, add a line: `- **Supersedes:** ADR-NNN (Title)`.
3. In the **old ADR**, update its status to: `**Superseded by:** ADR-MMM (Title)`.
4. **Both links must be present.** A one-directional link is a documentation defect.

The old ADR's **Context, Decision, and Consequences** sections remain unchanged. Only the status line is updated. This preserves the historical record of *what was decided* while pointing readers to *what replaced it*.

### 3. Immutability Policy

Once an ADR is marked `Accepted`:

- **Do not rewrite the decision.** The decision reflects what was true at a point in time.
- **Do not delete the ADR.** Ever.
- **Do not edit the Context, Decision, or Consequences sections** to reflect a different decision.

The following edits **are permitted** on an Accepted ADR:

- Updating the status (e.g., to `Superseded by` or `Deprecated`).
- Adding a `## Related ADRs` section at the bottom (cross-links).
- Adding a `## Last Reviewed` date.
- Correcting typos, broken links, or formatting.

If a reader following the old ADR would now do something different, the ADR must be superseded by a new one [citation:4].

### 4. Obsolescence Handling

If a decision is no longer applicable **and no replacement ADR exists** (e.g., the technology was removed entirely, or the concern evaporated):

1. Update the status to `**Deprecated**`.
2. Add a brief `## Deprecation Note` at the bottom explaining *why* the decision no longer applies.

Do not supersede a decision that has no successor. `Deprecated` is the correct status for "this no longer applies, and nothing replaced it."

### 5. File Naming and Numbering

- Files are numbered: `NNN-title-slug.md` (e.g., `053-adr-lifecycle-standard.md`).
- Numbers are **never reused**, even if an ADR is deleted before acceptance.
- The next ADR is always `(highest existing number + 1)`.

### 6. Required Sections

Every ADR must contain:

1. **Title** (`# ADR-NNN: Descriptive Title`)
2. **Status** (one of the four valid values)
3. **Context** (the problem, forces, and constraints)
4. **Decision** (what was decided, in imperative language)
5. **Consequences** (what becomes easier or more difficult)

Optional sections:

- **Decision Drivers** (why this decision was made)
- **Considered Options** (alternatives and why they were rejected)
- **Related ADRs** (cross-links)
- **References** (external sources)

### 7. Status Section Format

The status must be declared as a Markdown heading or bold line directly after the title:

```markdown
# ADR-NNN: Title

## Status
Accepted

## Context
...


Or, for compact ADRs:

markdown

# ADR-NNN: Title
- **Status:** Accepted
- **Date:** YYYY-MM-DD
## Context
...

**Consistency is required.** Once an ADR is written in one format, do not change it in a later edit.

---

## Consequences

### Positive

- **Instant navigability:** A reader can scan the status line and know whether the decision is load-bearing, historical, or obsolete.
    
- **Historical integrity:** The append-only log is preserved. No decision is ever lost.
    
- **Clear supersession chains:** Bidirectional links make the evolution of decisions traceable.
    
- **Tooling-free:** The standard requires no YAML parsers, no front matter, and no external tools. Plain Markdown is sufficient.
    
- **Alignment with industry practice:** The status vocabulary (`Proposed`, `Accepted`, `Deprecated`, `Superseded`) matches the de facto standard used across mature ADR ecosystems [](https://raw.githubusercontent.com/NelCit/shader-clippy/refs/heads/main/docs/decisions/README.md#1)[](https://raw.githubusercontent.com/obot-platform/obot/main/adr/README.md#1)[](https://raw.githubusercontent.com/Dotfusion/engineering-docs/refs/heads/main/engineering/architecture-decision-records.md#1).
    

### Negative / Trade-offs

- **Manual enforcement:** There is no automated validator. Consistency depends on discipline during authoring and review.
    
- **Retroactive cleanup required:** The 52 existing ADRs will need to be audited and, where necessary, have their status lines updated to conform to this standard. This is a one-time cost.
    
- **Status alone is not a quality signal:** An `Accepted` ADR is not necessarily a _good_ decision. The standard governs lifecycle, not correctness.
    

---

## Related ADRs

- **ADR-054 (if created):** Architectural Index — a thematic map of which ADR governs which area.
    

---

## References

- [ADR GitHub Organization: Status Field](https://adr.github.io/madr/decisions/0008-add-status-field.html) [](https://adr.github.io/madr/decisions/0008-add-status-field.html)
    
- [shader-clippy ADR README: Statuses and Naming](https://github.com/NelCit/shader-clippy/blob/main/docs/decisions/README.md) [](https://raw.githubusercontent.com/NelCit/shader-clippy/refs/heads/main/docs/decisions/README.md#1)
    
- [obot-platform ADR README: Supersession Semantics](https://github.com/obot-platform/obot/blob/main/adr/README.md) [](https://raw.githubusercontent.com/obot-platform/obot/main/adr/README.md#1)
    
- [AWS Prescriptive Guidance: ADR Process](https://docs.aws.amazon.com/prescriptive-guidance/latest/architectural-decision-records/adr-process.html) [](https://docs.aws.amazon.com/pt_br/prescriptive-guidance/latest/architectural-decision-records/adr-process.html#1)
    

---

_This ADR governs the lifecycle of all ADRs in this repository. It is itself subject to the rules it defines._

