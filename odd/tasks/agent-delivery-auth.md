# Feature: agent-delivery-auth

Status: Active — plan only, no implementation yet.
Lane: docs-only (no cluster validation; `wt hook pre-merge --dry-run` + `check-base-integrity.sh` at close).

## Objective

Remove the blanket reservation of push / PR-create / merge to the human and
replace it with a reversibility-based authority matrix, so agents can deliver
(reviewable, reversible operations) while destructive operations stay human.

## Specs

- S1 (scope): three files. Repo: `AGENTS.md` (repo-scoped override),
  `.agents/skills/gt-pr-workflow/SKILL.md` (agent mode). Global (outside this
  worktree, applied separately): `/home/aner/AGENTS.md` (replace the
  reservation sentence with a pointer to the matrix).
- S2 (agent-may): branch push non-force, PR create/update on own branches,
  merge of own PRs when green.
- S3 (human-only): force-push, branch/remote deletion, secrets, remote/prod
  ops, merge with red CI or failing gate, `wt merge` (still forbidden).
- S4 (merge gate — DECISION OPEN, recommended A):
  - A: merge iff CI green + `check-base-integrity.sh --all` PASS + PR authored
    by the same agent + no `do-not-merge` label.
  - B: auto-merge hygiene/docs only; features human-merged.
  - C: explicit human `/lgtm` per merge (status quo, changes nothing).
- S5 (PR defaults, already in skill v2.0.0): `--assignee` + one `type:*`
  label from branch prefix, body from `.forgejo/PULL_REQUEST_TEMPLATE.md`
  filled (never template-only), `label list` verified.
- S6 (rollout dogfood): this change ships on branch `docs/agent-delivery-auth`;
  the FIRST PR under the new rule is created by the human (last one under the
  old rule); from its merge the new rule applies. Test PR: the cosmetic
  `rotationOwner` duplicate in `secrets/contract.yaml` (agent-created AND
  agent-merged).
- S7 (out of scope): YOLO block semantics unchanged; no changes to CI gates,
  base-integrity script, or branch protection; global rollout deferred until
  the repo pilot proves out.

## Tasks

- [ ] T1 Record merge-gate decision (A/B/C) with reason.
- [ ] T2 Edit `AGENTS.md` (repo override section).
- [ ] T3 Edit `gt-pr-workflow` SKILL.md (agent mode + gate).
- [ ] T4 Edit `/home/aner/AGENTS.md` (replace reservation sentence).
- [ ] T5 Push branch, create PR (human, last under old rule), merge, close.
- [ ] T6 Test PR (`rotationOwner` fix) fully agent-run under the new rule.
- [ ] T7 (deferred) Global rollout decision.

## Log

- L1 (2026-11-08, user verbatim): "que regla del repo dice que es mio? tenemos
  que ELIMINAR esa regla, los agentes tienen que ser ables de crear PRs, push,
  mergeo, etc etc. Planea ese refining del harness, me llama la atencion que
  este en tal estado."
- L2: context — session ran under `AGENTS.md` reservation ("push, pull request
  creation, and merge remain the user's decisions") while the YOLO block
  already grants standing permission for non-force pushes and PR creation.
  PR #327 was human-created with an empty (template-only) body and 13 pending
  checks; runner pod predates the token rotation (restart pending).
