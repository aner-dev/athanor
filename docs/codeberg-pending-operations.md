# Codeberg Pending Operations (UI)

Human-gated Codeberg steps the agent must not run alone. No token values live here — names only.

## P1 — Create PAT `codeberg-issue-filer` (pending)

- Where (human): Codeberg → Settings → Applications → Generate New Token.
- Name: `codeberg-issue-filer`
- Access: All (needed to act on `forgejo/forgejo`, not owned).
- Scopes (minimal): `read:repository` + `write:issue`.
- Do not reuse: `flux-bootstrap-token` (no `write:issue`), `mise-workstation-token` (read-only), `tea-cli` (broad: `write:repo` + `write:user`, retired CLI name).
- CLI note: `tea` is retired; the vigente CLI is `gt` (`gt --host https://codeberg.org`). A PAT is not created with another PAT via API — creation is web UI.
- If the agent must use it later: seed via blind ceremony (`host:seed`-class, no value in transcript), consume in one process via `GITEA_TOKEN` + `GITEA_CLI_HOST=https://codeberg.org`. Never paste the value in chat.

## P2 — Post upstream issue `forgejo/forgejo` (pending-policy)

- Status: pending-policy. Codeberg 2026-07 motions ban mostly-AI repos (vibe-coded projects); a single human-posted feature request is not that, but an agent-posted token action looks more bot-like, so the human posts when policy appetite allows.
- Endpoint (verified 2026-11-13): `GET /repos/forgejo/forgejo` 200; `POST /repos/forgejo/forgejo/issues` without token 401 `token is required`.
- Draft title: `PR list: show source (head) branch again, or make it optional`
- Draft body:

```md
## Needs and benefits

Since #6522 (fixing #5009, #6080) the PR list only shows the target branch.

When several PRs are open in parallel from different worktrees against the
same base (e.g. all against `main`), the list rows look identical except for
`opened by <user>`, which does not discriminate. The detail view shows
head/base but the list does not.

Use case: parallel worktrees, one branch per worktree, triaging from the PR list.

## Proposal

Show `head → base` again in the list, or add an instance-level option to
restore it (default off to keep #5009's noise reduction for AGit).

Refs: #5009, #6522.
Forgejo version: 17.0.1.
```

- Local workaround (landed): PR titles carry `[<type>/<slug>]` per `docs/conventions/pr-standard.md` because the list shows title only.
- Source branch decision: `docs/pr-branch-visibility` (`odd/tasks/pr-branch-visibility.md`, commits `d28b3a2c`/`59a19f3e`/`5e9a98ee`).

## Log

- L1 2026-11-13: noted from PR-list thread; P1/P2 pending, no token values stored.
