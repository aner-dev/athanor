# Homelab docs — start here

Single-node Kubernetes homelab (`athanor`), fully GitOps-managed. Two doors.

## Door 1 — Evaluating this homelab (hiring)

1. [Guides tour](guides/README.md) — evaluator and operator tracks.
2. [ADRs](adr/) — every infrastructure decision recorded ([lifecycle](adr/053-adr-lifecycle-standard.md), [index](adr/INDEX.md)).
3. [Conventions](conventions/) — naming, labels, manifests, [mise toolchain](conventions/tooling-mise.md).
4. [Validation layers](guides/testing-and-validation.md) — lint, build, and schema checks as scripts, not just docs.
5. [TILs](til/) — what broke and what was learned.

## Door 2 — Operating this homelab

- [Guides tour](guides/README.md) (operator track: runbooks, references, cheatsheets).
- [Conventions](conventions/) (the standards changes must follow).
- [ADRs](adr/) (check `Status` before changing anything load-bearing).

## Map

- [adr/](adr/) — architecture decision records + lifecycle + index.
- [conventions/](conventions/) — naming, labels, file structure, tooling standards.
- [guides/](guides/) — runbooks, references, proposals + guided tour.
- [til/](til/) — dated learnings + contract + index.
- [research/](research/) — deep-dives + postmortems + [index](research/INDEX.md).
