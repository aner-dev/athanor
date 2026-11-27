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
(`upstream:gentle-shell/odd/tasks/2180-model-source-task-record.md`).

Nothing else. A previous draft of this standard proposed ten more sections
(`Authorized scope`, `Delegation mandate`, `Route declaration`, `Applicable
checks`, `Delivery strategy`, `Risk classes`, `Base (locked)`, `Non-Goals`,
`Rollback`, `Close-out contract`, `Progress`) and every one of them was removed:
delivery strategy and test runner are header lines, route is already required per
task, base belongs in the branch line, and scope, non-goals and rollback are
constraints, i.e. an `S#`. When a repo-wide fact seems to be missing from the
shape, it belongs in its own home below — never restated inside a plan.

## Header metadata (Status lifecycle)

Every `odd/tasks/*.md` carries two header lines (header lines, never a new
`##` section — the four-part shape above is fixed):

```markdown
Status: <Draft|Active|Closed>. Date: <YYYY-MM-DD> (last Status change).
Supersedes: <odd/tasks/<older>.md — omit when N/A>. Superseded-by: <odd/tasks/<newer>.md — omit when N/A>.
Lane: <L2-L3 local|instant|disposable-full|live|none> (why this lane for this diff).
```

`Lane:` is required on Active plans and validated by `scripts/check-odd-plan.sh`
(rule 7: value must be one of `L2-L3 local`, `instant`, `disposable-full`,
`live`, `none`). The lane is the coordinator's routing verdict for the diff:
docs/values-only → `L2-L3 local` (no cluster); app manifests → `instant` (bare
k3s per worktree, flannel default, no Cilium); CNP/network/Flux-structure →
`disposable-full` (Cilium + Flux bootstrap from the slice branch, CNP dry-run
gate); live cluster → `live` (post-merge single-writer only); no manifests at
all → `none` (with justification). Home of the routing rule:
`.agents/skills/k3d-local-dev/SKILL.md` Decision Gates (link, never copy). What each
lane may touch, who executes it, and the gates it must prove:
`docs/conventions/implementation-lanes.md` (link, never copy).

| Status | Meaning |
|---|---|
| `Draft` | Backlog, no execution authorized (lands via `docs/` + PR per S2 of `agentic-harness-standard.md`). |
| `Active` | Execution authorized in the named branch. |
| `Closed` | Terminal: merged or retired. |

`Date` is the last Status transition, not the last edit (any `## Log`
append also touches the file). `git log` stays the truth for recency;
`Date` answers "when did it become Closed" without digging.
Supersession links are bidirectional when they apply: the old plan carries
`Superseded-by`, the new one carries `Supersedes` (a one-directional link is
a documentation defect, per the ADR-053 §2 rule this mirrors). Upstream is
silent here — the harness fixes the shape but standardizes no metadata
vocabulary (the only signal is the still-open `Gentleman-Programming/gentle-shell#1160`,
which leans toward front-matter and is undecided) — so this fills a local
gap and contradicts nothing. No backfill: new plans are born with the
header, touched plans gain it in their own feature branch (same scoped
doctrine as S20).

## Where the repo-wide standards live (link, never copy)

| Fact | Home |
|---|---|
| Validation layers L1–L6 and the scoped-gate doctrine | `docs/guides/testing-and-validation.md` |
| Lane taxonomy, gates per lane, and the declaration recipe | `docs/conventions/implementation-lanes.md` |
| PR body, evidence fields, `Risk:` | `.forgejo/PULL_REQUEST_TEMPLATE.md`, `docs/conventions/pr-standard.md` |
| RDD/TDD baseline and the risk-class list | ADR-089 |
| Session handoff and close-out obligation (until the dedicated standard lands; tracked in `odd/tasks/agentic-harness-standard.md` T4) | `odd/TEMPLATE.md` `## Log` rule + `scripts/check-odd-plan.sh` S6 |
| Delegation triggers and routing | `AGENTS.md` |
| Branch vocabulary, worktree rules, post-merge phase | `docs/conventions/branch-worktree-naming.md`, `docs/conventions/worktree-workflow.md` |
| API-backed config-as-code live apply proof | `docs/conventions/config-as-code-apply-proof.md` |
| Feature identity: one live document per branch, rounds extend, `Parent track:` | `docs/conventions/branch-worktree-naming.md` |

## Artifacts

- Template: `odd/TEMPLATE.md`
- Check: `scripts/check-odd-plan.sh` — validates the harness shape plus three repo
  rules: (a) a task marked `[x]` must have a `## Log` entry citing its handoff
  envelope (`odd/<feature>/handoff/<phase>`); (b) the header carries a valid
  `Status`/`Date` line and any `Supersedes`/`Superseded-by` path must exist
  with a matching backlink; (c) an Active plan carries a valid `Lane:` routing
  verdict (closed vocabulary). Enforcement is scoped (changed plans vs a base
  ref, same doctrine as S20) — never repo-wide. Those two rules are what make
  the close-out obligation and the plan lifecycle unforgettable without
  repeating a paragraph in every plan.

## Re-verification

The template mirrors the harness shape as of the installed gentle-pi. Re-check it
against `orchestrator-memory.md` § Organic feature continuity on every
gentle-shell upgrade — see the `gentle-shell-update-tracker` skill.
