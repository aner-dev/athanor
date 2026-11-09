---
name: forgejo-token-ceremony
description: "Trigger: mint PAT, rotate bot token, persistent bot credential, token ceremony, ESO Ready for Forgejo. Ordered mint-use-verify choreography: the agent mints inside a manifest ceiling, the human's only act is the ack."
license: Apache-2.0
metadata:
  author: aner
  version: "0.2.0"
  status: experimental
---

# Forgejo Token Ceremony

## Activation Contract

Apply when a track needs a Forgejo token minted, rotated or revoked — an
ephemeral track token, a standing path credential, or a bot PAT. Ordering only
(steps 1–7 with gates). Scope semantics: `forgejo-token-lifecycle.md`;
authorization model: ADR-111; consume both, duplicate neither.

## Hard Rules

- **One human act: the ack.** The agent reads the credential from OpenBao and
  mints inside the ceiling; the human says yes to the exact request. No UI
  visit, no `bao kv put` typed by hand, no shell in the pod.
- **The ceiling is the control, not the ack.** `scripts/host-mint.manifest`
  bounds what may be minted, per account, deny by default. The ack is a
  decision recorded in the plan's Log — never describe it as enforcement.
- **Out-of-ceiling is a human password run.** Anything the manifest does not
  allow is path (b) in the lifecycle doc: the human at the password prompt.
  Never widen a ceiling to avoid that conversation.
- **Mint-use-DELETE.** Every mint prints an audit line with the token id; the
  lifecycle is not closed until `mise run host:revoke -- --account <name>
  --id <id>` succeeded or the token is a declared standing credential.
- **Never print or persist MATERIAL.** Placeholders (`<token>`) in output,
  files, manifests, commits, chat. The minted value goes to stdout once, into
  one process.
- **`gt auth token` is forbidden.** It prints the secret. Auth state is
  names-only (`gt auth status [--verify]`, a human command).

## Decision Gates

| Gate result | Path |
|---|---|
| `gt:check-scopes` exit 0 (matrix covers need) | **(a) no mint** — reuse the account, continue the track |
| `gt:check-scopes` exit 1, scope inside the ceiling | **(b) agent mint** — `host:mint` with request → ack → mint (steps 2–5) |
| scope outside every ceiling, or a provider-UI-only credential | **(c) human** — provider UI or password run, per the lifecycle doc |

Matrix: `scripts/gt-check-scopes.manifest` (listed = held, else deny).
Ceiling: `scripts/host-mint.manifest` (listed = mintable, else refuse).

## Execution Steps

1. **Gate.** `mise run gt:check-scopes -- --user <name> --require
   <scope> [...]`. Record exit; route (a), (b) or (c).
2. **Request (b only).** `mise run host:mint -- request --account <name>
   --scope <scope> --purpose "<track>"`. It prints account, scopes, purpose,
   token name, delete plan and a nonce; it creates nothing. Hand that block to
   the human.
3. **Ack.** The human answers; append the request and the yes to the driving
   plan's Log as `L<n>`. No ack, no mint — that is the whole of the human act.
4. **Mint.** `mise run host:mint -- mint ... --ack <nonce>`. The value goes to
   stdout once (capture it into the one process that needs it, or into
   `host:seed` for a standing record); the audit line with the token id goes to
   stderr.
5. **Plumb.** Standing credential → `mise run host:seed` (create is plumbing;
   an existing property needs `--rotate` + its own ack). Workload payload →
   converge + ESO, names only.
6. **Verify by effect.** One scoped consumer operation. Never read a value
   back to "check" it. `mise run host:mint -- status` proves ceiling and no
   drift; it proves nothing about the consumer.
7. **Revoke.** `mise run host:revoke -- --account <name> --id <id>`. Ephemeral
   tokens die here; a standing token is declared in the plan and rotates on its
   cycle.

## Revoke Sweeps (dead UI tokens)

Single-use track tokens (`*-single-use`, `cli-*-bypass-*`, dated names)
accumulate in the provider UI long after their track closes. Sweep them, one
by one, never in bulk:

1. **List** (human pastes the UI token table, or names + last-used only —
   never values). Filter: name matches a dead track AND (`last used` older
   than the track's close date, or `No recent activity` with a standing
   successor in place).
2. **Prove disuse.** The token's purpose must resolve to a closed track
   (odd Log, merged PR) or a superseded standing credential. "Probably
   unused" is not proof — skip it and name it in the report.
3. **Revoke by origin.** Manifest-minted (audit id on file) →
   `mise run host:revoke -- --account <name> --id <id>`.
   UI-issued without an audit id → the human deletes it in the UI (human
   act, like the ack); the agent never asks for the value.
4. **Verify.** Re-list; the row is gone. One revocation that breaks a live
   consumer is rolled back by re-minting inside the ceiling (steps 2–5),
   then recorded as a lesson — never by widening anything.

## Output Contract

Return: route (a/b/c); scopes required vs held vs minted; the ack Log entry
reference; the token id and its DELETE outcome; ESO Ready state when a workload
payload was involved; verify-by-effect evidence; manifest annotation.

## References

- `docs/adr/111-host-credential-provisioning-under-one-unlock.md` — the
  authorization model, and which parts are controls versus records.
- `docs/conventions/forgejo-token-lifecycle.md` — normative lifecycle and the
  scope model.
- `docs/conventions/host-credential-standard.md` §6 — seeding and minting
  routes.
- `scripts/host-mint.manifest` — the ceiling.
- `scripts/gt-check-scopes.manifest` — the measured grants.
- `gt-core` — env transport, auth status.
- `references/rationale.md` — why the split is where it is.
