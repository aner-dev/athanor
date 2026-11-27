# Convention: config-as-code live apply proof

A green PR proves that desired state exists in the repository. It does **not** prove that an API-backed application received that state. For config-as-code systems with a live mirror, the close-out must include a separate live apply proof.

## Quick path

1. After merge, check out the canonical base (`forgejo/main`) in a clean worktree.
2. Read the same registry/asset files the PR changed; never apply from a stale local branch.
3. Create a temporary credential with the narrowest available scope.
4. Run the reconcile tool in this order:
   - `--check` — expect drift if the live state is old;
   - `--apply` — apply only the declared desired state;
   - `--check` — must print `NO DRIFT`.
5. Delete the temporary credential.
6. Record counts, final state and credential deletion in the feature evidence or Engram mirror.

## Hard rules

- UI clicks are never the fix for drift; they hide it. Re-run the reconciler from versioned state.
- Never bulk mark read, wipe entries, delete stored data or change retention to make a counter look better.
- Never print a credential, API key, password or secret value. Deliver credentials through process-local mechanisms such as curl config stdin.
- If live apply is not authorized, report the drift as a blocker; do not claim the change is complete.
- If `--check` does not converge after `--apply`, stop and report the drift. Do not hand-edit live state to force equality.

## Evidence to record

| Field | Example |
| --- | --- |
| Base ref | `forgejo/main = 5f94f66dc` |
| Tool | `scripts/miniflux-user-settings-reconcile.sh` |
| Pre-check | exit 1, drift on two users |
| Apply | `APPLIED changes=2` |
| Post-check | `NO DRIFT` |
| Credential | temporary key deleted, no value printed |
| Observable state | theme, stylesheet bytes, custom_js bytes, counts |

## Applies to

- Miniflux feeds: `scripts/rss-feed-reconcile.sh`.
- Miniflux user settings: `scripts/miniflux-user-settings-reconcile.sh`.
- Any future API-backed registry where repo files are the SSOT and application state lives elsewhere.

## Does not apply to

- Pure docs/research changes with no live mirror.
- Workload manifests reconciled by Flux, which have their own GitOps proof path.
- Irreversible migrations or destructive data operations, which need their own authorization and runbook.

## Related

- `docs/conventions/odd-plan-standard.md` — ODD lifecycle and close-out evidence.
- `docs/conventions/worktree-workflow.md` — post-merge phase and lane retirement.
- `docs/guides/miniflux-rss-setup.md` — Miniflux SSOT boundaries.
