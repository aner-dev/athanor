# docs/agent-tooling-hygiene — ODD feature document (Step 0)

Objective: document agent tooling hygiene rules — where branches are born, that `pi`/`gentle-shell` are not mise-managed, and the mise shim fallback-chain gotcha. These rules prevent operational time sinks when agent tooling breaks after upgrades or config changes.

Problem: a feature branch was checked out in the principal worktree, and a `gsh upgrade` broke `gentle-shell`/`pi` with a mise error that pointed at the wrong cause. Both were operational time sinks; this records the rule and the mechanism so neither repeats.

Scope (4 files, zero manifests, zero Flux, zero cluster):
- `AGENTS.md` — new Operating Boundaries bullet: branches are born in worktrees, never in the principal checkout
- `docs/conventions/tooling-mise.md` — two `What NOT to do` bullets: no mise-managed `pi`/`gentle-shell`; no abandoned installations
- `docs/til/2026-10-18-mise-shim-fallback-chain.md` — new TIL: a dangling mise shim falls through to the next binary on `PATH`
- `docs/til/2026-10-19-pi-provider-key-resolution.md` — new TIL: a provider can vanish from the model list and the session silently falls back to a free model
- `docs/til/README.md` — index row for the new TIL

Out of scope: `.config/wt.toml`, `mise.lock`/`mise.toml` (verify-only), any cluster ops (L6 never runs for docs), feature branches in principal worktree, llm-usage docs (another work unit).

Acceptance criteria per file:
- `AGENTS.md` contains exactly one new bullet after the "Worktrees are human-only" anchor
- `docs/conventions/tooling-mise.md` contains exactly two new bullets after the "No `lock --bump` in automation" anchor
- `docs/til/2026-10-18-mise-shim-fallback-chain.md` exists with the documented contract
- `docs/til/2026-10-19-pi-provider-key-resolution.md` exists with the documented contract, in English, and links the sysadmin ADR-009 as the authoritative decision
- `docs/til/README.md` has a new row at the end of the index

Applicable checks: structural readback per file, index row presence, anchor count verification. No L6.

TDD: off. Source: docs-only, no test runner configured. Ordinary functional checks only.

Delivery strategy: 4 INDEPENDENT files (disjoint scope, merge in any order), all doc updates, base `forgejo/main`. No slicing needed (each <100 lines).

Route declaration: direct inline (delegation unavailable — model unavailable: opencode/muse-spark-1.3-contributor-free; disclosed). Mechanically applying validated text from /tmp/opencode/agent-tooling-hygiene/. Changes are read-only-doc updates; no runtime or cluster impact.

## Tasks

- [ ] 1 — Add branches-born-in-worktrees bullet to `AGENTS.md` (S1, S2)
- [ ] 2 — Add mise-managed pi/gentle-shell bullets to `docs/conventions/tooling-mise.md` (S3, S4)
- [ ] 3 — Create `docs/til/2026-10-18-mise-shim-fallback-chain.md` TIL file (S5)
- [ ] 4 — Add TIL row to `docs/til/README.md` index (S6)
- [ ] 5 — Add TIL `docs/til/2026-10-19-pi-provider-key-resolution.md` + index row (S7)

## Progress

- 2026-10-18: Step 0 tracker drafted + committed to `docs/agent-tooling-hygiene` branch as single-file conventional commits; Engram mirror pending.
- 2026-10-19: Added S7/T5 — TIL for the OpenRouter provider key resolution (`!command` from Pi's `auth.json`) and the silent fallback to a free model when `enabledModels` falls through. Authoritative decision: ADR-009 in the `sysadmin` repo; Engram mirror saved under projects `sysadmin` (#876) and `homelab` (#877).