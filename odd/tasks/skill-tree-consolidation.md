# Skill tree consolidation

The repo keeps two agent-skill trees — `.agents/skills/` (~95 skills, referenced
by every `docs/conventions/*.md`, and what the harness actually loads) and
`.opencode/skills/` (12 entries, 5 of them unique to that tree). Six skill names
exist in both, and four of them have silently drifted apart. This track makes
one of them the single physical copy.

Lane: `chore/skill-tree-consolidation`, stacked on `docs/velero-backup-standard`
(PR #904) because that PR edits both copies of `workload-decision-review`;
parent merges first.

## Specs

- **S1** — owner order: *"deduplicá el skil, resolvamos esa deuda y todas las
  deudas ahora"*. Deduplication is the deliverable; it is not acceptable to leave
  two divergent copies with a warning note.
- **S2** — measured drift (2026-11-25, `diff` of each pair):

  | Skill | `.agents` | `.opencode` | Drift |
  | --- | --- | --- | --- |
  | `internal-app-exposure` | 69 | 69 | identical |
  | `namespace-contract` | 76 | 76 | identical |
  | `app-template-workload` | 67 | 67 | 4 lines — `.agents` carries the ADR-113 HARD DEFAULT and version 1.2 |
  | `helmrelease-baseline` | 79 | 70 | 11 lines — `.agents` carries the whole "Upgrade Remediation" section |
  | `design-cilium-policy` | 214 | 149 | 349 lines — `.agents` SKILL.md is the superset, but `.opencode` has a `references/` directory `.agents` lacks |
  | `workload-decision-review` | 189 | 176 | 271 lines — `.agents` is the refined "WHAT combined / HOW split" rewrite; `.opencode` is the older v0.3.0 `experimental` variant |

- **S3** — canonical content is `.agents/skills/`: every convention document links
  into it, it holds the newer doctrine in all four divergent pairs, and the
  harness registry resolves the shared names from it (`.opencode`'s copies are
  shadowed and therefore dead weight for the primary runtime).
- **S4** — **no content may be lost.** Anything present only in `.opencode`
  (notably `design-cilium-policy/references/`) must be ported into the `.agents`
  copy. Dropping something requires a recorded reason in `## Log`.
- **S5** — one physical copy per shared name: `.opencode/skills/<name>` becomes a
  directory symlink to `../../.agents/skills/<name>`. The five names that exist
  only under `.opencode` (`adr-author`, `net-probe`, `repository-lookup`,
  `values-review`, `victoriametrics-ops`) and `_shared/` are untouched.
- **S6** — drift must fail loudly next time: a checker script proves every shared
  name is a symlink into `.agents/skills/`, so a reintroduced duplicate is a red
  check, not a silent fork.
- **S7** — the change is plumbing, not doctrine: no skill body may be rewritten
  in this track beyond S4's porter step, and the `workload-decision-review` text
  landed by PR #904 is the accepted content for that file.

## Tasks

| ID | Task | Specs | Risk |
| --- | --- | --- | --- |
| T1 | Write this document, commit as commit #1 of the lane | — | none |
| T2 | Reconcile the four divergent pairs: confirm `.agents` wins, port anything unique from `.opencode` (S4), and list every decision in the commit message | S3, S4, S7 | item 3 — the skills are prompts other skills and conventions consume; a lost paragraph changes behaviour with no test to catch it |
| T3 | Convert the six shared `.opencode/skills/<name>` directories to symlinks into `.agents/skills/` (S5) | S5 | item 3 — if a runtime refuses symlinked skill dirs it loses those six; the rollback is one `git revert` of this commit |
| T4 | Add `scripts/check-skill-parity.sh` (S6): fail when a shared name is a real directory whose bytes differ, and when a symlink points outside `.agents/skills/`. Run it: green on this branch | S6 | none |
| T5 | Wire the checker into `.forgejo/workflows/pr-gate.yaml` as a GATE **only after** it is proven green in the mode CI runs it (vendored checkout + setup step); otherwise land it as SIGNAL with the promotion condition written next to it | S6 | item 5 — a red gate blocks every PR in the repo |
| T6 | Record the rollback instruction where a reader will find it (this document + the checker's `--help`) | S5 | none |

## Log

**L1 — owner order (verbatim).** "1: deduplicá el skil, resolvamos esa deuda y
todas las deudas ahora."

**L2 — why this is not cosmetic.** The drift is not stylistic: `.opencode`'s
`helmrelease-baseline` lacks the `upgrade.remediation` doctrine (the
time-to-rollback budget measured on the 2026-11-13 Forgejo outage),
`app-template-workload` lacks the ADR-113 HARD DEFAULT, and
`workload-decision-review` still told reviewers that Velero's engine detail
"belongs to the velero worktree" — a claim that was already false when PR #904
found it. A skill that is shadowed by a newer copy is not harmless: it is a
second source of truth that reads as authoritative.

**L3 — inventory caveat found while measuring.** `rg` in this repo skips dotted
directories (`.agents/`, `.opencode/`, `.config/`) unless invoked as `rg -uu`, so
a "no stale references" sweep over the repo reports clean while inspecting zero
skill files. Any future sweep of skill text must use `rg -uu`; the first pass of
PR #904 got this wrong and had to be corrected.

**L4 — scope boundary.** "All debts" in L1 is read as: the debts this track can
close by itself (the duplicate tree, its drift gate, and the `rg -uu` hazard once
recorded). It does NOT include the two open infrastructure debts named in
`docs/conventions/backup-lanes.md` §7 — the missing "zero successful backups in
24h" alert and the absent offsite destination — which are separate lanes with
their own risk (alert wiring and storage topology respectively).

**L5 — reconciliation decisions and the S4 drop record (worker T2, reviewed by
the parent).** `.agents/skills/` won all four divergent pairs and **no `.agents`
content was deleted** (`git diff --cached --stat`: 0 deletions under `.agents`).
Per pair:

| Skill | Winner | Ported from `.opencode` | Dropped, and why |
| --- | --- | --- | --- |
| `internal-app-exposure` | identical, nothing to do | — | — |
| `namespace-contract` | identical, nothing to do | — | — |
| `app-template-workload` | `.agents` (strict superset: ADR-113 HARD DEFAULT, `version: 1.2`), assets byte-identical | — | nothing: `.opencode` was a subset |
| `helmrelease-baseline` | `.agents` (strict superset: `## Upgrade Remediation (auto-rollback budget)` — the time-to-rollback doctrine), assets byte-identical | — | nothing: `.opencode` was a subset |
| `design-cilium-policy` | `.agents` SKILL.md (214 lines) | `references/analysis-checklist.md` and `references/cnp-schema.md` byte-exact (hash-verified), plus `references/cnp-review-mode.md` carrying the Phase 0/0.5 baseline, inline validation and the review-mode severity ladder; 3 `## References` bullets added to SKILL.md (the only prose touch, +7 lines) | Phase 1/2 wrapper text — fully redundant with the two ported reference files |
| `workload-decision-review` | `.agents` (PR #904's text is the accepted content, S7) | — | Q2a/Q2e/Q2f worked examples (now routed to `docs/guides/storage-management.md:155` and the `storage` skill); the `subPath`-for-the-writer instruction (defective: breaks hardlink imports across `EXDEV`, and the `.agents` copy already carries the corrected rule); the Velero engine paragraph (superseded by `backup-lanes.md` R1/R2/R4); the rustfs OTLP worked example (recorded in `odd/tasks/observability-docs.md` L8/L9); the `metadata: 0.3.0/experimental` frontmatter (the `.agents` tree carries no metadata block for these skills) |

**L6 — what the consolidation does and does not fix.** It removes the second
source of truth and makes a reintroduced duplicate a red check. It does **not**
fix the inconsistencies the ported files carry: `cnp-schema.md` §5 still reads as
egress policy on `toFQDNs` while ADR-122 owns that question, and
`cnp-review-mode.md` counts "exactly 5 live policies" as of 2026-11. Both now
carry an explicit precedence/staleness header pointing at the ADR, because a
ported snapshot that reads as current policy is the same defect class this track
exists to kill. Refreshing their content is a separate slice.

**L7 — gate wiring (T5) and rollback (T6).** `scripts/check-skill-parity.sh` lands
wired as a **SIGNAL** job (`skill-parity`, `continue-on-error: true`) in
`.forgejo/workflows/pr-gate.yaml`, not as a GATE: a checker wired red blocks every
PR in the repo, so it must first prove it exits 0 *inside* CI (vendored checkout
resolving, bash present). Promotion condition is written next to the job: one
green CI run on a PR whose head follows this commit → drop `continue-on-error`
and rename to GATE. Structural proof taken here: `yq '.jobs | keys'` parses the
whole workflow and lists `skill-parity`. `yamllint` is not part of that proof —
`.yamllint` ignores `.forgejo/` on purpose, so linting the file means nothing.

Rollback, in one line and in three places (this document, the checker's `--help`,
the workflow comment): `git revert <commit>` restores the per-tree copies. The
failure mode it protects is a runtime that refuses symlinked skill directories —
if that happens, only the six affected names are restored, and the reconciliation
work of L5 survives untouched because it lives in `.agents/`.

**L8 — scope check on the port.** Two ported files stay byte-exact
(`git hash-object` matches the retired `.opencode` copies); the two that carry
dated or superseded statements (`cnp-schema.md`, `cnp-review-mode.md`) got a
precedence/staleness header **prepended only** — no sentence of ported content was
edited. Their hashes therefore differ from the originals by exactly that header,
which is the deliberate exception to "byte-exact": a snapshot that reads as current
policy is the defect class this track exists to remove.
