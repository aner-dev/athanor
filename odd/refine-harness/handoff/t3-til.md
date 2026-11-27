# Handoff T3 — TIL: a Proposed ADR the practice refutes

Date: 2026-11-11. Route: inline (parent), lane `L2-L3 local`.

- New `docs/til/2026-11-11-proposed-adr-refuted-by-practice.md` — one idea: `Proposed` is
  a parking lot, not a protection. `check-adr.sh` validates status vocabulary, NNN
  uniqueness, bidirectional links, filename-wins and INDEX-vs-file consistency — it never
  validates that a status is honest, so `Proposed` passes while being wrong.
- `docs/til/README.md` `## Index`: one row appended, per the contract in `README.md:6-13`
  (no frontmatter: this file is not RSS-intended) and the precedent that a new TIL adds a
  row.

## Evidence

`tail -3 docs/til/README.md` shows the row last in the index; `head -3` of the TIL has the
H1 and the file follows the house three-section shape (`## Contexto`, `## La sorpresa`,
`## Qué hacer la próxima vez`), matching `2026-11-06-transparent-socket-mark-clobber.md`.

Content is sourced, not invented: `headscale-operator` and `bao-operator` exec lines,
`scripts/check-adr.sh` check list, and the human-relay alternative documented in ADR-080's
own Context.
