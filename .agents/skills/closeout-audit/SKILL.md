---
name: closeout-audit
description: "Trigger: cerrar walk tree, closeout audit, está todo creado, revisión de harness. Audit promises, docs and harness deltas read-only."
license: Apache-2.0
metadata:
  author: aner
  version: "0.1.0"
  status: experimental
  adr: ""
  tags: "closeout,audit,context-curation,harness"
---

# Walk-tree closeout audit

## Activation Contract

Use once per finished walk tree when the operator asks if everything is created, documented and curated. Not for pre-deploy gates (`pre-deployment-audit`), doc authoring (`fix-docs`) or compaction (`session-hygiene`).

## Hard Rules

- Read-only: no edits, commits, pushes, PRs, `kubectl` mutations or registry refresh. Changes need separate human authorization.
- Bind scope to `forgejo/main@<sha>` via `git rev-parse`; never fetch. Report if local `main` diverges.
- Promise source: ODD tracker read to `## Log`. Without one, the parent supplies the verbatim request, PR numbers and SHAs; report "no tracker".
- Every verdict cites `path:line`, output or effect. `AUSENTE` names searched paths and coverage. File presence alone ⇒ `UNVERIFIED`.
- Delegate one bounded child to a configured read-only verifier (`gentle-ai-verify` where available); pass exact skill paths, no paraphrase. If unavailable, run inline and report the fallback.
- Allowed probes: `git` read commands, `mise run gt:agent -- pr view/checks`, read-only `kubectl get/describe/logs`. Missing tooling ⇒ `UNVERIFIED`, never a pass. No secret values.
- Engram: check `mem_*` availability; if absent report `UNAVAILABLE` and defer any save.
- Registry is generated: propose refresh, never hand-edit `.atl/skill-registry.md`.

## Decision Gates

| Situation | Action |
| --------- | ------ |
| Tracker has `S#`/tasks | One `VERIFIED`/`GAP`/`UNVERIFIED` row per `S#` |
| No tracker | Reconstruct promises from verbatim request + diff; label them |
| Fix landed, no TIL/postmortem/research/INDEX row | Propose `fix-docs` triage; do not write it |
| Repeated gap, stale skill, new trigger, AGENTS/convention drift | Propose extend/delete/create with exact path and reason |
| Only presence proves it, or tool unavailable | `UNVERIFIED`; name the missing proof |

## Execution Steps

1. Capture scope: base SHA, tracker, `git status/log/diff`, PR state/checks when `gt` works.
2. Delegate the child with exact paths (below), a ≤2k-token evidence handoff and zero edits; synthesize its findings.
3. Audit three axes: promises → evidence; docs per `fix-docs`; harness (AGENTS.md pointer, skill trigger/duplication, conventions, editors if the repo defines them). Verify skill currency against `forgejo/main`; stale doctrine is not evidence.
4. Prefer effect proof (tests, PR state, live `/ping`-class probe) over file presence; mark gaps explicitly.
5. Fill `assets/closeout-report.md`. Proposals carry owner and exact path; the human authorizes execution.

## Output Contract

Return: report; commands run; three verdict tables; files proposed (none created); Engram and registry status; residual risks, ambiguities and next authorized step.

## References

- `assets/closeout-report.md` — report template.
- `.agents/skills/fix-docs/SKILL.md`, `.agents/skills/documentation-audit/SKILL.md`, `.agents/skills/agentic-learning-loop/SKILL.md`, `AGENTS.md` — local house contracts.
- `/home/aner/.config/opencode/skills/skill-creator/SKILL.md`, `/home/aner/.config/opencode/skills/session-hygiene/SKILL.md` — skill creation and compaction boundary.
- Packaged `gentle-pi/skills/skill-registry/SKILL.md` (resolve via `<available_skills>`) — generated registry contract.
