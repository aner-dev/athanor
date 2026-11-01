---
name: renovate
description: >
  Trigger: renovate PR review, bot branch triage, grouping decision,
  automerge arming, L2/L3 on version bumps, bot-branch noise, renovate.json
  manager change. Agentic harness for the self-hosted Renovate runtime
  (CronJob renovate, platform=forgejo): review bot PRs against the
  automerge policy, approve grouping, keep every version bump coupled to
  L2/L3, enforce noise guardrails and the credential boundary. Use when a
  branch starts with chore/renovate-, when renovate.json changes, when a bot
  PR needs an arming decision, or when a version bump touches manifests.
  Never mints tokens; never prints secret values.
license: Apache-2.0
---

# Renovate (agentic harness)

Scope: homelab repo only. This skill is the agent-side runtime contract for
the self-hosted Renovate bot; the human side is
`docs/guides/ci/renovate-operator-guide.md` (T5), the merge rules are
`docs/guides/ci/renovate-automerge-policy.md` (T3), the credential rules are
`docs/conventions/forgejo-token-lifecycle.md` (T1). Read-only plus review
decisions — no cluster mutation, no secret MATERIAL anywhere.

## Review-PR (every `chore/renovate-*` PR)

1. Branch matches `<type>/<slug>` (`chore/renovate-*`; the `branch-name`
   gate enforces it — a `renovate/*` head is rejected by design).
2. Required checks are the pr-gate jobs in force (`branch-name`,
   `base-integrity`, `render` L2, `schema` L3 + touched contracts). A green
   run without arming stays open — never infer "it merged" from green; check
   the PR state (auto-merge-contract lesson).
3. Lane per T3: patch → arm after checks; minor → release notes + CRD sync
   for charts; major → own review + rollback plan in the body. Arming IS the
   review decision for patches.
4. Merge order: patches first, Actions pins before workload managers,
   oldest-first per manager, never stack over a pending minor.

## Grouping-approval

- Approve grouping by manager (helmv3, docker/oci, github-actions,
  mise, tofu), never across major boundaries. One manager = one blast
  radius and one reviewer context.
- A PR touching both Flux image-automation lines and Renovate lines is
  rejected and split (`ignorePaths`/manager scoping keeps the T7
  deduplication).

## Coupling L2/L3

- Every version bump renders and validates: L2 `kustomize build` + L3
  `scripts/validate-kubeconform.sh` run on every PR by design, including
  patch-only bumps. A bot PR that skips them (or vendors a schema gap) is
  rejected, not armed.
- CronJob digest bumps: the new digest must be resolved by effect
  (`crane digest ...`), never copied from a changelog. Record date + tool
  in the PR body.

## Noise guardrails

- `RENOVATE_AUTODISCOVER=false` until the human ceremony completes
  adoption (account + PAT + converge + verify-by-effect, T1); the config
  allowlist (`renovate.json` `repositories`) is armed since T7, but the
  runtime stays inert until then. Last verified 2026-11-01.
- One missed hourly run is tolerated, two are not (`RenovateStale`, 25 h
  window). A stale alert means drift accumulates — investigate the CronJob,
  not the schedule.
- Post-green pushes to a merged bot branch are forbidden (branch was
  auto-deleted; a push recreates it and moves `head.sha`): follow-up PR.

## Credential boundary (never-mint-token)

- The agent NEVER mints tokens under any path: path (a) needs the human's
  password run, path (b) the pre-approved matrix + audit — both start with a
  human act (`forgejo-token-lifecycle.md`). Finding an expiring PAT is a
  report to the human (90 d rotation, T5 ceremony), not a mint.
- Class analogy (`gh-core` C1/C1a/C2/C3): the human's credential (C1-like)
  stays the human's; automation consumes only the ESO-provided env
  (`RENOVATE_TOKEN` from secret `renovate`, Owner/Delete). Never print a
  value, never `gt auth token`, verify by effect only.
- `RENOVATE_GITHUB_COM_TOKEN` is unset by design (changelogs fetch
  unauthenticated, rate-limited): a PR body missing release notes for that
  reason is expected, not a defect — note it and move on.

## References

- Policy: `docs/guides/ci/renovate-automerge-policy.md` (T3)
- Human guide: `docs/guides/ci/renovate-operator-guide.md` (T5)
- Credentials: `docs/conventions/forgejo-token-lifecycle.md` (T1, persistent exception)
- Runtime: `apps/renovate/` (T2, not adopted until T7 + ceremony)
- Config: `renovate.json` repo-level only; admin config lives in CronJob env (T7)
- Decision record: `docs/guides/ci/renovate-bot-rationale.md`, ADR-015
