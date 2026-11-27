# ADR-125: Stateless OpenTofu for OpenBao Management

- **Status:** Accepted
- **Date:** 2026-11-13
- **Deciders:** Aner
- **Technical Domain:** Security / Secrets / PKI

## Context

`tofu/openbao` has no state backend: no `backend.tf`, no `.tfstate` in any checkout
(measured, not assumed). A `tofu apply` from a stateless checkout reads every resource
as "to add" (28 at last count, including auth mounts and PKI), so applying from a fresh
checkout would attempt to recreate the live vault. Prior records treat this absence as
background fact, never as a decision of its own: A6 (`a92bcb4`) removed the unwired
declarative payload path, ADR-088 §7 sets a remote encrypted state backend as a
*precondition* for restoring it, and `TODO.md` still lists enabling an S3 backend as
pending. No ADR governs the state question as its own topic — this record closes that gap.

The de-facto write paths (all PUT-idempotent, none requiring state) are: `bao policy write`
for policies (rendered from `tofu/openbao/base/policies.tf`, which remains the FORMA source),
and `mise run bao:converge` for KV payloads. Drift is covered at value level by
`mise run bao:audit --live`.

## Decision Drivers

- **Blast radius honesty:** Vault-provider state persists every secret read or written, in
  plaintext. Any state backend becomes credential storage, not infra data.
- **Scope fit:** The current `tofu/openbao` scope (~28 resources, single writer, idempotent
  documents, no destroy need) contains no problem that state solves (no destroy graph, no
  concurrent writers, no non-idempotent resources).
- **No silent debt:** Whatever is decided must be written down with its reopen triggers,
  so a future reader never has to re-derive it from a grep.

## Decision

Keep `tofu/openbao` management **stateless by explicit scope decision** (not by omission):

1. The `.tf` files remain the versioned FORMA source. State is intentionally absent.
2. The only writer paths are PUT-idempotent: `bao policy write <name> <rendered.hcl>` for
   policies and `mise run bao:converge` for KV payloads, both under the existing host-credential
   ceremony (root via `bao:auth -- --root`).
3. `tofu apply` from a stateless checkout is prohibited (empty state reads everything as
   "to add"). Enforcement lives in doctrine today (bao-operator skill); a wrapper-level
   refusal on empty state is an accepted follow-up, not a precondition.
4. This decision holds only while ALL of these preconditions stay true: single writer, no
   inter-resource dependencies requiring ordering, no destroy/rotation-destructiva governed
   need, no plan-before-apply gate requirement. If ANY fails, open the backend lane instead
   of stretching this decision.

## Consequences

### Positive

- **No new blast radius:** No state object holding plaintext secrets, no third party, no
  billing surface, no lockfile orphans, no chicken-and-egg (state of the vault depending on
  the vault for decryption).
- **Cheap and honest:** The write paths already exist and are already verified live; drift
  at value level is covered by audit.
- **Explicit scope:** The next reader finds a decision with triggers instead of an absence
  they must re-rationalize.

### Negative / Trade-offs

- **No destroy semantics:** A path removed from the repo stays alive in the vault forever.
  Removal, when ever needed, is a manual ceremony, not `tofu destroy`.
- **No motorized drift detection:** `plan -refresh-only` and `-detailed-exitcode` gating do
  not exist for this scope; audit compares values, never absences.
- **No concurrent writers:** A second writer (human + agent, or two agents) invalidates
  precondition 4 immediately.
- **FORMA/live skew risk:** If `.tf` FORMA and live config diverge without anyone running
  the read-back comparison, the skew is silent until audit. The read-back diff check
  (research §5.1) is the accepted mitigation.

## Related ADRs

- Amends the precondition record of [ADR-088](088-secret-payload-contract.md) §7 (remote
  encrypted state backend) by scoping it: the precondition stands, but is not pursued while
  the §Decision preconditions hold.
- Related: [ADR-046](046-remove-openbao-transit-management-from-opentofu.md) (tofu scope
  reduction precedent), [ADR-053](053-adr-lifecycle-standard.md) (lifecycle authority).

## References

- `docs/research/tofu-state-backend-options.md` — full options analysis (RustFS, free-tier
  clouds, encryption, triggers).
- OpenTofu docs, state purpose: https://opentofu.org/docs/language/state/purpose/
- OpenTofu S3 backend + `use_lockfile`: https://opentofu.org/docs/language/settings/backends/s3/
- OpenTofu state encryption: https://opentofu.org/docs/language/state/encryption/
- opentofu#907 / PR #1680 (no new backends in core): https://github.com/opentofu/opentofu/issues/907
- HashiCorp Vault + Terraform best practices: https://developer.hashicorp.com/vault/docs/configuration/programmatic-best-practices
