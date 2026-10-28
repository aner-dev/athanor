# TIL: custom `.opencode/agents/*.md` duplicate harness roles and rot silently

Date: 2026-10-21. Found while auditing OpenCode agent definitions in this repo after a
model-pinning session in `~/sysadmin` (Pi + gentle-shell provider pins).

## Context

This repo carries two OpenCode configuration surfaces:

- `opencode.json` — the harness-managed one. It defines `gentle-orchestrator` (primary),
  `explore`, `general`, `jd-judge-a/b`, `jd-fix-agent`,
  `review-{risk,reliability,readability,resilience,refuter,validator}` and the `sdd-*` family, all
  with `model: opencode/glm-5.3-flash`. Every subagent carries `hidden: true`.
- `.opencode/agents/*.md` — markdown agents. The location is valid per OpenCode's docs
  (per-project dir), and `gentle-ai` does **not** manage it: the harness materializes its own
  roles as entries *inside* `opencode.json` (prompt embedded from
  `internal/assets/opencode/agents/*.md`, `internal/components/opencodeagents/agents.go`), and
  `.opencode/agents/` appears in the harness only as a legacy-detection path for `sdd-*.md`.

Two files sat there: `athanor-author.md` and `athanor-reviewer.md`, both pinning
`model: opencode/muse-spark-1.3-contributor-free`. Nobody remembered creating them. An agent had.
Both were removed on 2026-10-21 once the duplication was confirmed against the gentle-ai docs;
the empty `.opencode/agents/` directory disappears with them.

## Surprise

**They are not overrides.** The filename becomes the agent name, so these are two *additional*
agents sitting next to the harness roles, not replacements of them. Which is worse, in three ways:

1. **They bypass Native Review Authority.** `athanor-reviewer` reviews homelab manifests without
   the 4R lens protocol and without the review authority the harness's `review-*` roles carry
   (gentle-ai docs: "Review authority remains native"). Because the harness's own subagents are
   `hidden: true` and these are not, they are the only visible / `@`-mentionable subagents in the
   runtime — so an orchestrator asked to "review this" can take the weaker path.
2. **They bypass the ODD writer routing.** `athanor-author` has `edit: ask` / `shell: ask` with a
   generic description, so it can be auto-invoked for writes instead of the bounded, spec-driven
   `gentle-ai-worker` (harness-owned, `task: deny`).
3. **Their `model:` pin is outside the harness's management, so it rotted.** gentle-ai's TUI model
   picker omits custom native agents (upstream issue #2098), so the pin cannot be reassigned from
   the UI. It pointed at a model OpenCode Zen later removed —
   `muse-spark-1.3-contributor-free` is gone from the live `/zen/v1/models` catalog even though
   models.dev still lists it — and it silently broke `gentle-ai-explore` scouts on 2026-10-20.
   Patching the model by hand only postpones the next rot.

The same failure shape appears one layer up: hand-edited harness config is lost on the next
sync. The Pi/gentle-shell SSOT is `~/sysadmin/configs/gentle-shell-isolated/`, propagated by
`mise run pi-config:apply` — editing `~/.pi/agent/models.json` directly is a temporary patch, not
a configuration.

## Next time

* Before adding anything under `.opencode/agents/`, ask whether a harness role already covers it:
  review → `review-*`, judgment → `jd-*`, implementation → `gentle-ai-worker`, exploration →
  `gentle-ai-explore`, verification → `gentle-ai-verify`. A custom agent is the exception.
* If a domain-specific agent is genuinely needed (e.g. "ADR compliance only", not a code
  review): no `model:` line (inherit the session model, which the TUI *does* manage),
  `hidden: true`, `mode: subagent`, and a description that states the scope and says it is not a
  code review. Never an "author" agent — writing already has an owner.
* Treat harness-generated config as generated: it has a generator and an SSOT. Edit the source,
  then run the generator.
* Close a session by reading the diff, not by assuming. An agent can add tracked files — agent
  definitions, skills, task docs — that the human never asked for. `git status` before "done" is
  the cheapest control there is.
