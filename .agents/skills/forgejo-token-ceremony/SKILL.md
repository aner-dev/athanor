---
name: forgejo-token-ceremony
description: "Trigger: mint PAT, rotate bot token, persistent bot credential, token ceremony, ESO Ready for Forgejo. Ordered mint-use-verify choreography where the human mints and the agent plumbs."
license: Apache-2.0
metadata:
  author: aner
  version: "0.1.0"
  status: experimental
---

# Forgejo Token Ceremony

## Activation Contract

Apply when a track needs a persistent bot PAT minted or rotated. Ordering
only (steps 1–7 with gates). Scope semantics: `forgejo-token-lifecycle.md`;
per-operation commands: `forgejo-token-operations.md` (renovate T8) —
consume both, duplicate neither. Mint-free auth: `gt-core`.

## Hard Rules

- **Human mints, agent plumbs.** Only the human creates a token. The agent
  never mints to widen its own scopes.
- **Never print or persist MATERIAL.** Placeholders (`<token>`) in output,
  files, manifests, commits, chat.
- **`gt auth token` is forbidden.** It prints the secret. Auth state is
  names-only (`gt auth status [--verify]`).
- **No writes before the gate passes.** Nothing mutates until step 1 is
  exit 0 (path a) or steps 2–4 complete (path b).

## Decision Gates

| Gate result | Path |
|---|---|
| `gt:check-scopes` exit 0 (matrix covers need) | **(a) no mint** — reuse account, continue track |
| `gt:check-scopes` exit 1 (missing scopes) | **(b) human ceremony** — steps 2–7 |

Matrix: `scripts/gt-check-scopes.manifest` (listed = granted, else deny).

## Execution Steps

1. **Gate.** `mise run gt:check-scopes -- --user <name> --require
   <scope> [...]`. Record exit; route (a) vs (b).
2. **Ceremony (b only).** Hand the human `assets/mint-request.md`. Stop, wait.
3. **Converge.** Human runs the converge lane. Agent sees names, never values.
4. **ESO Ready.** `ExternalSecret` `Ready=True`; key names only, never `.data`.
5. **Verify-by-effect.** A scoped consumer operation proves the chain.
6. **Audit.** No MATERIAL in logs, manifests, or worktree.
7. **Annotate.** Grant + date in the manifest (or proposal block).

## Output Contract

Return: path (a/b); scopes required vs granted; ESO Ready state;
verify evidence; manifest annotation or proposal block.

## References

- `docs/conventions/forgejo-token-lifecycle.md` — normative lifecycle.
- `scripts/gt-check-scopes.manifest` — scope matrix.
- `gt-core` — env transport, auth status.
- `references/rationale.md` — why the human mints.
