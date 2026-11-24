# Harness extension and agentic skills integration — boundary map

Status: Accepted analysis. Date: 2026-11-24.
Method: read-only evidence map of the installed `gentle-pi` package assets and the homelab skill trees; no live probe, no secret material. Companion to `docs/research/harness-analysis-2026-11-23.md`.

**Answer:** the Gentle Pi extension owns *how work is routed, tracked, verified and resumed*; the repo's agentic skills own *what domain rules and gates apply*. They meet at four seams: the prompt-injected effective skill view, exact skill paths handed to subagents, the ODD feature document every worker reads, and repo conventions that translate harness rules into executable checks. The integration is functional, but two on-disk skill trees and a disk-only registry make drift the main structural risk.

## Quick path

1. Read `<gentle-pi>/assets/orchestrator.md:5` for the assets root and `:15-29` for Task Size / Risk classification.
2. Compare the session's effective skills with the machine-local `.atl/skill-registry.md` (generated, never committed).
3. Open one domain skill, e.g. `.agents/skills/storage/SKILL.md:13-27`, and follow its authority chain to ADR → guide → convention.
4. Verify shape with `scripts/check-odd-plan.sh` and ADR consistency with `scripts/check-adr.sh`.

## 1. What the harness extension injects

| Area | Contract | Evidence |
| --- | --- | --- |
| Assets root | All lazy paths resolve from `GENTLE_PI_ASSETS_ROOT` | `<gentle-pi>/assets/orchestrator.md:5` |
| Task size | Small iff understood + contained risk + resumable from diff; high-risk item forces a named verifier | `<gentle-pi>/assets/orchestrator.md:15-29` |
| Mechanisms | Ask, Evidence-budget, Verification, Track, Writer, Incident, Context backstop; each fires only on its own trigger | `<gentle-pi>/assets/orchestrator-delegation.md:20-26` |
| Delegation handoff | Explorer returns ≤~2k tokens with `path:line` evidence; workers get nonempty `Allowed edit surfaces` and exact skill paths | `<gentle-pi>/assets/orchestrator-delegation.md:20-26,42-44` |
| ODD + TDD | Feature doc before first write; `## Specs`/`## Tasks`/`## Log`; test-first is always-on when applicable | `<gentle-pi>/assets/orchestrator-tracking.md:11,13,31` |
| Memory | File is canonical, Engram mirror refreshes per transition; resume via `mem_context` → scoped search → full observation → task file | `<gentle-pi>/assets/orchestrator-memory.md:7,18,20-24` |
| Verification | Writer names exact commands; independent verifier only for a named high-risk item; partial proof is reported, never promoted to PASS | `<gentle-pi>/assets/orchestrator-verification.md:7,18,28` |
| Skill discovery | Effective view = `<available_skills>` + `Effective session skills`; project copy wins; subagents get exact paths | `<gentle-pi>/assets/orchestrator-skills.md:7,14-16,22-27` |
| RDD ownership | RDD lifecycle instructions come from the provider bundle; the harness never invents them | `<gentle-pi>/skills/gentle-ai/SKILL.md:56-60` |

The generic `gentle-ai` skill restates the same sizing, trigger and test-first discipline (`<gentle-pi>/skills/gentle-ai/SKILL.md:17-20,44-48`). It is a *behaviour contract*, not a domain manual.

## 2. How a skill becomes visible

- Authoring: kebab-case `name` matching the directory, quoted trigger-rich `description`, license/metadata and a six-section order; `SKILL.md` is the SSOT (`<gentle-pi>/docs/skill-style-guide.md:39-49,50-68`).
- Indexing: `extensions/skill-registry.ts` writes `.atl/skill-registry.md`, scans `SKILL.md` files, parses frontmatter and derives the name (`<gentle-pi>/extensions/skill-registry.ts:26,184,223,261,449-455`). The index is a delegator-only cache, never a compiler and never committed here (`.atl/` is gitignored; `docs/guides/spoken-library-audio-optimization.md:206-209`).
- Runtime: the session sees the injected `<available_skills>` plus the `Effective session skills` table. A project skill with the same name beats the user-level copy (`<gentle-pi>/assets/orchestrator-skills.md:7`).

## 3. Worked integrations in this repo

| Skill | How it operationalises harness rules | Evidence |
| --- | --- | --- |
| `adr-author` | New ADR = next free NNN, Proposed status, metadata lock, bidirectional supersession, atomic INDEX row + chain, then `check-adr.sh` | `.opencode/skills/adr-author/SKILL.md:14-23,34-43` |
| `storage` | HOW-only; authority chain ADR → guide → convention; no secret MATERIAL, no push/PR/merge without an explicit order; ADR-145 class rule | `.agents/skills/storage/SKILL.md:13-27,66-72,103-126` |
| `gt-pr-workflow` | Canonical `mise run gt:agent -- <gt args>`, explicit `-R forgejo_admin/athanor`, full `--body-file` template, signed commits and one `type:*` label | `.agents/skills/gt-pr-workflow/SKILL.md:20-29,37-38,42-56` |
| `secret-contract-proposal` | Broker owns the contract write: `/tmp` proposal → dry-run → human diff approval → converge → audit; agent never handles values | `.agents/skills/secret-contract-proposal/SKILL.md:17-33,53-65,139-145` |
| `AGENTS.md` | Turns harness ideals into repo gates: `git commit -S -s`, forgejo canonical, base integrity across all worktrees, ODD size-routing, skill currency in stale worktrees | `AGENTS.md:38,96-100,107,109,114` |

`docs/conventions/odd-plan-standard.md:3-8,100-102` deliberately does *not* restate the plan shape: it points at the harness asset and re-verifies it on upgrade. `scripts/check-odd-plan.sh:5-13` enforces header/Specs/Tasks/Log and Status/Lane, but cannot prove the document was created before the first write.

## 4. Ownership matrix

| Concern | Harness extension owns | Repo skills own |
| --- | --- | --- |
| Routing | Trigger evaluation, explorer/verifier/writer admission | Domain-specific when to call a skill by trigger text |
| Work shape | ODD document, `## Specs`/`## Tasks`/`## Log`, todo projection | Task content: ADR rules, storage floors, PR template, contract ceremony |
| Evidence | Evidence budget, path:line handoffs, verification tiers | Exact commands and gate/signal classification (`check-adr`, `validate-*`, `testing:*`) |
| Delivery | Work-unit commits, review boundaries, RDD pointer | Signing, forgejo remote, base integrity, PR body and labels |
| Memory | Canonical file + Engram mirror + resume order | Where domain decisions land (ADRs, guides, trackers) |
| Safety | Destructive/publishing confirmation norms | Secret MATERIAL ban, FORMA-only contract, host credential boundaries |

## 5. Gap register

| Severity | Gap | Evidence | Recommendation |
| --- | --- | --- | --- |
| High | Two on-disk skill trees disagree about which loads | `.agents/skills/arr-stack-agentic-skills/SKILL.md:115-145` says both load; `docs/adr/113-chart-vehicle-default.md:9` and `docs/adr/134-vaultwarden-exposure-options.md:65` say the harness never loads `.opencode`; `adr-author` exists only in `.opencode` here | Declare `.agents/skills/` canonical, keep `.opencode` as generated mirror or remove it; add a CI check for drift |
| Medium | Registry is machine-local and disk-only | `.atl/skill-registry.md` is gitignored; `<gentle-pi>/assets/orchestrator-skills.md:14` warns it is not the full view | Never branch logic on it; refresh via `/skill-registry:refresh` and use injected paths for delegation |
| Medium | Base integrity lives in `AGENTS.md`, not in `gt-pr-workflow` | `AGENTS.md:96-100`; no occurrence in the PR skill | Add a one-line cross-reference in the PR skill so review checklists do not omit it |
| Medium | ODD timing is a harness rule, not a repo check | `<gentle-pi>/assets/orchestrator-memory.md:22`; `scripts/check-odd-plan.sh:5-13` checks shape only | Keep pre-write tracker creation in reviewer checklists; do not claim the script proves timing |
| Low | RDD on/off changes the verification path | `<gentle-pi>/assets/orchestrator-verification.md:7,18`; `<gentle-pi>/skills/gentle-ai/SKILL.md:56-60` | State the active mode in the PR evidence, never infer it from skill presence |
| Low | Repo ODD delegation is area-count-based, harness triggers are condition-based | `AGENTS.md:107` vs `<gentle-pi>/assets/orchestrator-delegation.md:20-26` | Treat AGENTS as the local override for scouts; harness triggers still govern explorer/verifier/writer admission |

## Checklist

- [x] Harness owns routing, tracking, verification, memory and skill-path resolution.
- [x] Repo skills own domain HOW and executable gates.
- [x] Four seams identified: effective view, exact paths, ODD doc, repo conventions.
- [x] Six gaps ranked with evidence and a concrete recommendation.
- [ ] Skill-tree drift resolved by a separate convention/ADR decision.

## Next step

Use this map when auditing a new skill or changing the harness version. Start with `docs/research/harness-analysis-2026-11-23.md` for incident-era lessons, then re-read `<gentle-pi>/assets/orchestrator-skills.md` after any upgrade before trusting cached skill paths.
