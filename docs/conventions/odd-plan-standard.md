# ODD Plan Standard (linker)

The shape of an `odd/tasks/*.md` feature document is defined by the harness, not
by this repo, and **this repo does not restate it**. Authoritative source:

`<gentle-pi>/assets/orchestrator-memory.md` § **Organic feature continuity** —
a header of two or three lines (objective, branch, delivery strategy, test
runner); `## Specs` with numbered `S#` requirements, constraints and acceptance
criteria with their checks; `## Tasks` with one line per task (stable ID, linked
`S#`, route, status, commit or RED/GREEN evidence); `## Log` last, `L1` holding
the user's original request verbatim.

Read that section before writing a plan. This file only says what the repo adds.

## The repo adds no sections

One optional section, justified by precedent rather than preference: `## Problem`
— the harness authors' own plan uses it
(`gentle-shell/odd/tasks/2180-model-source-task-record.md`).

Nothing else. A previous draft of this standard proposed ten more sections
(`Authorized scope`, `Delegation mandate`, `Route declaration`, `Applicable
checks`, `Delivery strategy`, `Risk classes`, `Base (locked)`, `Non-Goals`,
`Rollback`, `Close-out contract`, `Progress`) and every one of them was removed:
delivery strategy and test runner are header lines, route is already required per
task, base belongs in the branch line, and scope, non-goals and rollback are
constraints, i.e. an `S#`. When a repo-wide fact seems to be missing from the
shape, it belongs in its own home below — never restated inside a plan.

## Where the repo-wide standards live (link, never copy)

| Fact | Home |
|---|---|
| Validation layers L1–L6 and the scoped-gate doctrine | `docs/guides/testing-and-validation.md` |
| PR body, evidence fields, `Risk:` | `.forgejo/PULL_REQUEST_TEMPLATE.md`, `docs/conventions/pr-standard.md` |
| RDD/TDD baseline and the risk-class list | ADR-089 |
| Session handoff and close-out obligation (until the dedicated standard lands; tracked in `odd/tasks/agentic-harness-standard.md` T4) | `odd/TEMPLATE.md` `## Log` rule + `scripts/check-odd-plan.sh` S6 |
| Delegation triggers and routing | `AGENTS.md` |
| Branch vocabulary, worktree rules, post-merge phase | `docs/conventions/branch-worktree-naming.md`, `docs/conventions/worktree-workflow.md` |

## Artifacts

- Template: `odd/TEMPLATE.md`
- Check: `scripts/check-odd-plan.sh` — validates the harness shape plus one repo
  rule: a task marked `[x]` must have a `## Log` entry citing its handoff
  envelope (`odd/<feature>/handoff/<phase>`). That single rule is what makes the
  close-out obligation unforgettable without repeating a paragraph in every plan.

## Re-verification

The template mirrors the harness shape as of the installed gentle-pi. Re-check it
against `orchestrator-memory.md` § Organic feature continuity on every
gentle-shell upgrade — see the `gentle-shell-update-tracker` skill.
