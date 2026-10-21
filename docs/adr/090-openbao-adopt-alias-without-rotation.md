# ADR-090: Adopt Alias Without Rotation

- **Status:** Accepted
- **Date:** 2026-10-21
- **Deciders:** Aner
- **Technical Domain:** Security, Secrets Management, GitOps
- **Supersedes:** none (amends the ADR-088 generator vocabulary by adding to it)

## Context

ADR-088 canonicalised property spellings in the payload contract and made converge
additive-only: it creates a missing record or a missing property and preserves
everything else. It never renames and never deletes. Migrating a spelling therefore had two
possible shapes — a provider rotation, or no migration at all.

Live evidence at the time of writing, by property name only:

- the KV record `k8s/cert-manager/desec` carries the legacy property `api-token`, while the
  contract declares `api_token`;
- the KV record `k8s/forgejo-runner/forgejo-runner` carries `RUNNER_UUID` and `RUNNER_TOKEN`,
  while the contract declares `runner_uuid` and `runner_token`.

The consequence was a broken projection: the `ExternalSecret`s could not find the canonical
property, so the consumers had nothing to read.

One further constraint shaped the design. The legacy spellings are **not declarable**: the
contract requires `snake_case` properties with one spelling per property
(`docs/conventions/external-secrets-contract.md` §5), and the audit enforces it. The legacy
property can therefore never become a contract property, and the migration can never be expressed
as "two spellings of the same property". It has to be expressed as a declaration on the new
property that names the old one once.

## Decision

Extend the contract's generator vocabulary with `adopt:<OLD>`, and activate it with an explicit
converge override.

- The contract declares the migration intent on the new property: `generator: adopt:<OLD>`.
- The operator activates it with `mise run bao:converge -- --adopt-alias OLD=NEW` (repeatable, one
  `OLD=NEW` pair per occurrence).
- Converge copies the **live value of OLD** from the same OpenBao record into NEW. No provider
  call, no generated material, no environment variable, and no change to `rotationClass` or
  `rotationOwner`. **It is not a rotation.**
- OLD is never declared in the contract, never written by converge, never deleted, never rotated.
  It stays in the live record as `live-extra` information permanently. The adoption is a one-shot
  migration of a **value**, not a permanent alias.
- The override is validated against the contract before anything is written: each pair must match
  exactly one declared `adopt:<OLD>` property, and a duplicated source is an error.
- A declared but unactivated migration is never silently skipped: converge refuses to create the
  property, writes nothing, and names the exact override to run.
- The new property wins: when NEW already exists, converge keeps its value — no copy, no rotation,
  no write for that property.
- `--rotate` on a property that declares `adopt:<OLD>` is refused: the source is a frozen legacy
  value, so there is nothing legitimately rotatable behind it.
- The audit reports a completed adoption as `INFO adopt-alias: OLD→NEW` and a pending declaration
  as a warning, never as an error while the legacy property is live.

The normative text is `docs/conventions/external-secrets-contract.md` §6 (the generator table) and
§7 (the lifecycle). ADR-088 is **not** edited: its Decision stands, and this record adds to the
vocabulary it established (ADR-053 §3).

## Consequences

### Positive

- A spelling migration no longer requires a provider rotation ceremony; the value moves without
  touching material or leaving OpenBao's read path.
- The audit stays green through the pending window, so a declared migration is not drift.
- The intent is auditable in git: the pair is visible in the contract before and after the run.
- Nothing is implicit. The override is explicit, so a migration cannot happen by accident, and a
  forgotten one fails loudly instead of half-applying.

### Negative / Trade-offs

- The legacy property coexists indefinitely and permanently, by design. Consumers that still read
  the old spelling keep working; nobody is forced to clean up what converge will not delete.
- The contract carries a transitional declaration that must be retired after the ceremony, by
  restoring the property's real generator (`external:ENV_NAME` or `random:*`).
- Adoption and rotation are different paths, and the operator must know which one applies. Until
  the declaration is retired, `--rotate` refuses the property.

## Related ADRs

- **Amends:** [ADR-088](088-secret-payload-contract.md) (Secret Payload Contract) — its generator
  vocabulary gains `adopt:<OLD>`; its Decision, rotation classes and property rules are unchanged.
  Both records stay `Accepted`; no supersession in either direction.
- **Constrained by:** [ADR-053](053-adr-lifecycle-standard.md) (accepted Decisions are never
  edited; vocabulary changes are recorded by a new ADR).

## References

- `docs/conventions/external-secrets-contract.md` §6 (generators) and §7 (adopt alias lifecycle).
- `secrets/contract.yaml` — the declarations of the pending migrations.
- `docs/guides/homelab-secret-management.md` §9 — the operator ceremony.
