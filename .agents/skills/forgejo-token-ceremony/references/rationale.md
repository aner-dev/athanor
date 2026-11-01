# Rationale (why the ceremony is shaped this way)

- **Human mints:** scope grants are authorization decisions, not plumbing.
  An agent that mints its own credential can widen its own authority
  silently. The human authorizes operation + scope once (lifecycle doc
  §Why: the `write:issue` mid-flight failure on PRs #133/#134).
- **Verify-by-effect:** reading a credential back to "check" it prints
  MATERIAL and proves nothing about the consumer path. A scoped consumer
  operation proves the whole chain (secret → ESO → app → API).
- **Manifest fail-closed:** `gt-check-scopes.manifest` lists only measured
  grants; anything unlisted denies. Writes stay unprobed until a real
  operation proves them (probing a write mutates).
- **No duplication:** scope model and lifecycle WHAT live in
  `docs/conventions/forgejo-token-lifecycle.md`; per-operation commands
  will live in `forgejo-token-operations.md` (renovate T8). This skill is
  the ordered runtime choreography that consumes both.
