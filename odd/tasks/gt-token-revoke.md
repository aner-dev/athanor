# docs/gt-token-revoke — CLI-only PAT revoke gap in gt-core

Status: Active.
Lane: docs-only (no cluster validation; `wt hook pre-merge --dry-run` + `check-base-integrity.sh` at close).

Close the `gt forgejo CLI harness` gap: PAT revoke must work through CLI,
nothing via UI. `gt` 0.2.0 has no token subcommand; the path is `gt api`,
with one auth caveat found live.

## Specs

- S1 (revoke target): `personal-site-registry-pull` (Nov 2) in `forgejo_admin`
  revokes by ID; never touch `gt-https`, `tea-https-*`, `podman-cli-*`,
  `renovate-bot`, nothing with recent use.
- S2 ( Endpoint ): `DELETE /users/{username}/tokens/{token}`, swagger:
  "token to be deleted, identified by ID and if not available by name".
- S3 (auth caveat): token auth on DELETE is rejected
  (`auth method not allowed`, probed 2026-11-09); retry with basic auth and
  the admin password from KeePassXC in the human shell, `unset` after.
- S4 (verify by effect): re-list `users/<user>/tokens --jq '.[] | {id, name}'`
  (names/dates only, never values); the ID must be gone.

## Tasks

- [ ] T1 Write this doc as commit #1 on `docs/gt-token-revoke`.
- [ ] T2 Add the PAT-revoke bullet + gate row to `gt-core` SKILL.md (v0.2.0 → v0.2.1).
- [ ] T3 Commit, `check-base-integrity.sh --base forgejo/main --all`, push, open PR (`type:docs`).

## Log

- L1 (2026-11-09, verbatim): "podemos hacer revoke PAT management through CLI ? quiza encontramos un gap en el 'gt forgejo CLI harness', todo debe ser through CLI y nada de UI"
- L2 (2026-11-09, verbatim): "propone el refinment del gap del harness, asi creamos un slice PR y lo añádimos"
- L3 evidence: `admin user list` shows only `forgejo_admin` + `renovate-bot`;
  `personal-site-registry-pull` id 38 (created 2026-11-02) in `forgejo_admin`;
  no 5-char account and no `portfolio-site` token exist in this instance.
