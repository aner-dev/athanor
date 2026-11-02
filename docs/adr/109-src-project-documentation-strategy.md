# ADR-109: `src/` Project Documentation Strategy and Decorative Identity Governance

- **Status:** Proposed
- **Date:** 2026-11-01
- **Deciders:** Aner
- **Technical Domain:** Documentation Governance

## Context

Two tracks converged on the same gap. First, the `src/` lane (ADR-074,
Proposed; contract in `src/AGENTS.md`) governs code, builds, and deploy —
but says nothing about documentation beyond "operator README". The operator
is becoming a dev-team-of-one with more personal software projects landing
in `src/`, and without a documentation strategy each project invents its own:
README folklore, decisions in chat logs, portfolio cases by accident.

Second, the decorative track (Mercury banner in `docs/media/`, media
contract checker, `media-signal` CI job) needed a normative home. The only
existing record is `docs/research/alchemy-topology.md` (status: research):
valuable context, but not binding on anyone — and its proposed
vessel→workload mapping table (Alembic=status-api, Azoth=Flux,
Crucible=Longhorn) contradicts the operator's explicit constraint that
alchemy never enters technical documentation as operational metaphor.

## Decision Drivers

- One ladder for every project: a future reader (or agent) should know
  exactly which docs a `src/` app owes and which it has earned.
- Earned, never prefilled: empty template sections rot; missing records of
  real decisions are worse.
- Decorative vocabulary needs exactly one normative home with a hard
  boundary, or it leaks into identifiers and architecture prose.
- No new ceremony without a reader: reuse the ADR lifecycle, the
  conventions directory, and the lane contract that already exist.

## Decision

1. **Docs ladder L0–L3** (normative, operationalized in `src/AGENTS.md`):
   L0 operator README (required, part of the exit contract); L1 TIL (when
   something bit you); L2 ADR (when a decision constrains future work —
   ADR-053 lifecycle + ADR-055 governance + atomic INDEX update); L3
   portfolio case (curated only, via `docs/portfolio/content-spec.md`
   allowlist rules, never automatic).
2. **`docs/conventions/visual-identity.md` is the single normative
   decorative reference.** It promotes the research doc's naming rules and
   visual direction, records the decided vocabulary (athanor name, Mercury
   ☿ emblem, palette, tagline), the `docs/media/` source of truth, the
   per-surface rules, and the hard boundary: alchemy in display names and
   prose only — never in identifiers, never as operational metaphor, never
   in `ubiquitous-language.md`.
3. **The vessel→workload mapping table is REJECTED** (2026-11-01): putting
   alchemy terminology inside technical documentation. Revisit allowed only
   as portfolio-colophon framing, never as component naming.
4. **The research doc stays as history**, annotated with its promotion,
   the mapping rejection, and the alembic→Mercury supersession. History is
   not rewritten; authority moves forward.

## Consequences

### Positive

- Every future `src/` project gets its documentation expectations on day
  one, in the file agents already read (`src/AGENTS.md`).
- Decorative decisions stop being re-litigated per project: one emblem, one
  palette, one boundary, one file.
- The mapping rejection is on record with reason + date, so a future
  session doesn't "rediscover" the same metaphor.

### Negative / Trade-offs

- One more convention to read; mitigated by keeping it short and linking
  it from exactly the two places that need it (this ADR, `src/AGENTS.md`).
- ADR-074 is still Proposed, so this ADR constrains a lane whose own
  foundation isn't Accepted yet — accepted risk, recorded here: if 074 is
  ever rejected, this ADR's ladder section falls with it.

## Related ADRs

- ADR-053 (ADR lifecycle), ADR-055 (ADR governance).
- ADR-074 (`src/` lane — this ADR strategies its documentation).
- `docs/conventions/visual-identity.md`, `docs/conventions/ubiquitous-language.md`,
  `docs/portfolio/content-spec.md`, `docs/research/alchemy-topology.md`.

## References

- Session track: `odd/tasks/visual-identity-src-docs.md`.
- Engram mirror: topic `visual-identity-src-docs`.
