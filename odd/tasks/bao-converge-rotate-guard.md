# bao-converge rotate guard — refuse a blind rotation of provider-owned credentials

Branch `fix/bao-converge-rotate-guard`. `bao:converge --rotate` on a property whose
generator is `external:ENV_NAME` overwrites it with whatever the operator's shell
carries, and it never asks the provider. On 2026-10-21 that silently replaced the
Forgejo runner registration credentials with a pair Forgejo does not know; the
working pair survived only in the KV version history and had to be restored by
`bao kv rollback`. The convention already states the correct order — "provider API,
then `converge --rotate`" (`docs/conventions/external-secrets-contract.md` §8) — but
nothing enforces it.

Tracker: T1-T3. Verification is by effect: the unguarded call must fail without
touching OpenBao, the acknowledged one must proceed, and the audit must stay clean.

## Specs

- **S1** — Operator authorisation, verbatim: "dale, crea el worktree nuevo con 'wt switch --create <feat/name> --base forgejo/main --no-cd' (o el comando 'wt' que creas razonable y mas optimo)." This authorises the scope stated in the same conversation: `--rotate` on `rotationClass: external` must fail unless an explicit `--rotate-external` is passed, citing the convention's mandatory order.
- **S2** — The guard must be an acknowledgement, not a policy engine: it never asks OpenBao whether the value is legitimate (it cannot), it only forces the two-step. Properties with `rotationClass` other than `external` keep working exactly as today; `adopt:` and `none` keep their existing refusals.
- **S3** — No secret value may be printed at any point, and a refused rotation must not write: the refusal happens during argument parsing, before the live record is read.

## Tasks

- **T1** — Guard in `mise/tasks/cluster/bao-converge`: `--rotate-external` flag, usage text, and a refusal whose message names §8 and the property's `rotationOwner`. Links S1, S2, S3. Route: inline.
- **T2** — Document the flag and the mandatory order in `docs/conventions/external-secrets-contract.md` §8/§9, so the convention and the tool agree. Links S1. Route: inline.
- **T3** — Verification: `bash -n`, the unguarded call fails without a `Converging` line (no read, no write), the acknowledged call passes the guard and dies later at auth in a token-less shell, `scripts/validate-secrets-contract.sh` and `mise run bao:audit` stay green. Links S2, S3. Route: inline.

## Log

- L1 — Operator authorisation, verbatim: "dale, crea el worktree nuevo con 'wt switch --create <feat/name> --base forgejo/main --no-cd' (o el comando 'wt' que creas razonable y mas optimo)." plus, in the same message, the context of the proposal: "- Guarda en bao:converge (--rotate sobre rotationClass: external debe exigir --rotate-external) + bao:prune → feature chica, plan ODD propio. Este incidente es el L1 perfecto: rotar una credencial que emite otro sistema la invalida en silencio."
- L2 — Evidence for the incident (same conversation, measured): a `bao:converge --rotate` on `k8s/forgejo-runner/forgejo-runner.{runner_uuid,runner_token}` wrote digests that do not match the runner pod's mounted Secret; the working pair lived in versions 19/20 while version 21 (`21:42:39Z`) held the invalid one, restored with `bao kv rollback -version=20` and verified by effect (`declared successfully` after an ESO force-sync and a runner restart).
- L3 — Deliberate scope call: `bao:prune` is NOT in this feature. It is a separate capability (a new task with its own dry-run and confirmation semantics) and bundling it would mix a guard with a new command in one review. Recorded here so the omission is visible, not forgotten.
