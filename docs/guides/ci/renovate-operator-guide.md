# Renovate operator guide (human)

Date: 2026-11-01. ODD `renovate-bot-integration` T5. For the human who owns
the `renovate-bot` account, the PAT ceremony, and the merge decisions. The
agentic side lives in the `renovate-*` skill (T6); the merge rules in
`renovate-automerge-policy.md` (T3); the credential rules in
`forgejo-token-lifecycle.md` (T1). This guide is the hands-on sequence.

## Install (one-time)

1. Uncomment the adoption line in `apps/kustomization.yaml` (`./renovate/production/`).
   Nothing else deploys it: the entry stays commented until the human
   ceremony completes (account + PAT + converge + verify-by-effect, T1)
   and you choose to adopt. Last verified 2026-11-01.
2. Print values, never secrets: `git diff --stat`, L2 `kustomize build
   apps/renovate/production`, L3 `bash scripts/validate-kubeconform.sh
   apps/renovate`. Then `scripts/check-base-integrity.sh --base forgejo/main --all`.
3. Merge the adoption PR. Flux reconciles `apps/renovate/` (namespace, ESO,
   CNP, CronJob inert with `RENOVATE_AUTODISCOVER=false`, VMRule staleness).

## Configure (T7 fills, you review)

- Admin config = CronJob env only (`RENOVATE_PLATFORM`, `RENOVATE_ENDPOINT`,
  `RENOVATE_TOKEN`, `RENOVATE_AUTODISCOVER`): never in `renovate.json`
  (Renovate ignores self-hosted options there and may raise a config error).
- `renovate.json` (repo root) holds repo-level config only: `platform`,
  `repositories` allowlist, managers per grouping policy (T3). Review every
  manager addition like a firewall rule: each one is a new egress + PR lane.

## Schedule

- `23 * * * *` hourly (offset avoids the top-of-hour herd). Active deadline
  600 s, `Forbid` overlap, history 1/3.
- `RenovateStale` fires after 25 h without a successful run (15 m `for:`).
  One missed run is tolerated, two are not — treat the alert as "drift is
  accumulating silently", not as a paging emergency.

## PAT rotation (90 d, human ceremony)

1. Create/mint as `renovate-bot` (non-admin) via path (a):
   `POST /users/renovate-bot/tokens` with minimum scopes
   (`read/write:repository`, `read/write:issue`, `read:user`, `read:package`
   only if proven) + `repositories: [forgejo_admin/athanor]` restriction.
2. Verify by effect, never by dereferencing: restricted token lists the repo
   OK and is rejected outside. `gt auth token` is forbidden (it prints).
3. Update the OpenBao record, `mise run bao:converge`, confirm
   `kubectl get externalsecret -n renovate` syncs and the next CronJob run
   authenticates (its log, not the value).
4. `mise run bao:audit --live` must stay green. Re-verify the restriction on
   every Forgejo server upgrade (pending vs 17.x at time of writing).

## Triaging bot PRs

Batch habit (no UI): every few days, one session lists open bot PRs,
reviews the green ones per the skill, and arms the patch lane. Armed PRs
merge themselves once green — nobody clicks Merge.

```sh
mise run gt:agent -- pr list -R forgejo_admin/athanor --state open  # filter chore/renovate-*
mise run gt:agent -- pr checks -R forgejo_admin/athanor <n>         # must be all success
# patch + green + diff reviewed → arm (arming IS the review, T3):
mise run gt:agent -- pr merge --auto -R forgejo_admin/athanor <n>
```

Caveats: `--auto` cannot combine with `--match-head-commit` (gt help),
so arm only with CI green AND the diff already reviewed — a post-arm push
still merges once green. Medido 2026-11-29 (#1139): en un PR ya verde el
scheduler puede tardar ~20 min en disparar; no re-armar ni mergear manual
en pánico — repetir `merge --auto` dice "already scheduled" (idempotente).
Minor/major are never armed: release notes + CRD
sync (minor, charts) or own review + rollback plan (major) first. The
weekly `check-renovate-prs` watcher (`mise run check:renovate-prs`, cron
Monday 11:00) reports which bot PRs are green and awaiting this session;
red/pending ones are CI's or the bot's problem, not yours.

1. Branch must be `chore/renovate-*` and pass every required check
   (branch-name, base-integrity, render, schema + touched contracts).
2. Patch: arm auto-merge per PR (the arming IS the review). Minor: read
   release notes + verify CRD sync for charts. Major: own review + rollback
   plan in the PR body.
3. Merge order: patches first, Actions pins before workload managers,
   oldest-first per manager, never stack over a pending minor.
4. Never push to a merged bot branch (it was auto-deleted; a push recreates
   it and moves `head.sha`). Follow-ups go in a new PR.

## Rollback

`git revert` the merge commit; Flux reconciles back. No forward-fix on a
broken automerge. If a bot PR broke the gate itself (red L2/L3 on every PR),
pause adoption (re-comment the `apps/kustomization.yaml` line) before
reverting — a repo-wide red blocks every PR in the repo, not just the bot's.

## `fluxcd/flux2/action@main`

Pinned in triage as floating-ref exception: the action is referenced `@main`
by the repo's own workflows. Renovate's `github-actions` manager will
propose pinning it to a SHA; accept that PR only after confirming the pinned
SHA still tracks the vendored checkout action contract (`.forgejo/actions`
must stay the vendored `checkout@main`). If the pin breaks the gate's
expectations, exclude `fluxcd/flux2/action` explicitly in `renovate.json`
and document why.
