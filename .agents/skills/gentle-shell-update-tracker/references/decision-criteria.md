# Decision Criteria — gentle-shell Update Tracker

## What gentle-shell updates affect this homelab

`gentle-shell` is the Pi coding agent harness (el Gentleman). Updates affect:

| Area | Impact | Include? |
|------|--------|----------|
| **Agent orchestration / ODD workflow changes** | Changes how tasks are routed, delegated, tracked | **Yes** — may change your daily workflow |
| **Skill system / registry** | New skills, trigger changes, registry format | **Yes** — you use project skills heavily |
| **Subagent delegation logic** | When/how agents are spawned, context passing | **Yes** — you rely on delegation |
| **Memory / Engram integration** | Context persistence, recall changes | **Yes** — if you use memory |
| **RDD / review integration** | Review gates, consent flows, native review | **Yes** — if RDD is enabled |
| **TUI / keybindings / prompt templates** | UI changes, new shortcuts, prompt changes | **Flag** — only if you use the TUI |
| **SDK / extension API** | Breaking changes to extension points | **Flag** — only if you write extensions |
| **Internal refactors, dependency bumps, CI, docs** | No user-facing behavior change | **No** — noise |
| **New features you don't use** | e.g., new model providers, non-relevant integrations | **No** — noise |

## Relevance Heuristics (apply in order)

1. **ODD / orchestration change** → `SKILL.md`, `orchestrator-*.md`, delegation triggers, task routing → **ALWAYS INCLUDE**
2. **Skill system change** → `skill-registry`, `skill-creator`, trigger words, frontmatter spec → **INCLUDE**
3. **Delegation / subagent change** → `orchestrator-delegation`, `subagent_*` tools, context passing → **INCLUDE**
4. **Memory / Engram change** → `orchestrator-memory`, `mem_*` tools, capture/recall → **FLAG** (if you use memory)
5. **RDD / review change** → `gentle_review`, `rdd-defect-workflow`, consent flows → **FLAG** (if RDD enabled)
6. **TUI / prompt / keybinding change** → `upstream:docs/tui.md`, `upstream:docs/keybindings.md`, prompt templates → **FLAG** (if you use TUI)
7. **SDK / extension API change** → `upstream:docs/sdk.md`, `upstream:docs/extensions.md`, breaking changes → **FLAG** (if you write extensions)
8. **Everything else** → dependency bumps, internal refactors, CI, docs, providers you don't use → **EXCLUDE**

## Example Noise Patterns (auto-skip)

- `chore(deps): bump @types/node from 20 to 21`
- `refactor: internal plugin loader`
- `docs: fix typo in README`
- `ci: update github actions versions`
- `feat: add openrouter provider` (you don't use it)
- `feat: add vscode extension` (you don't use vscode)