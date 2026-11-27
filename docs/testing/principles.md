# Principles

## Testing is required, not an improvement

Testing is REQUIRED for a modern programming project, whatever the landscape —
not a "mejora". This is a philosophical user perspective (Engram obs 1417):
a cluster without a standardized test suite is incomplete by definition,
not improvable by taste.

## Status vocabulary

Three words, fixed meanings. Terms live in
`docs/conventions/ubiquitous-language.md`; this file only uses them.

- **gate** — must pass, blocks progress.
- **signal** — report-only, advisory; red is information, not a block.
- **planned** — agreed and specified, not yet implemented. A row becomes
  `signal` only after it produces a real verdict on a real reconcile; a row
  that cannot run reliably stays `planned` rather than being quietly dropped.

## Validation vs testing

- **Validation** proves manifests are correct *before* Flux reconciles.
  Question: "is this YAML well-formed, renderable, schema-valid?"
  Runtime: workstation, no cluster.
- **Testing** proves the cluster behaves *after* Flux reconciles.
  Question: "does it work?" Runtime: live cluster (or a disposable one).

Different questions, different runtimes. A green L1–L4 never implies behavior;
a green smoke test never implies the next render is valid.
