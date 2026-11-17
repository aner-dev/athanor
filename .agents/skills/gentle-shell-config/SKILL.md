---
name: gentle-shell-config
description: "Trigger: gentle-shell config, models not showing, /reload not working, enabledModels, provider setup. Configure gentle-shell models/providers correctly: distinguishes runtime (~/.gentle-shell/agent/) from SSOT (~/sysadmin/configs/), documents what /reload recovers vs what requires restart, and the enabledModels glob pattern."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

## Activation Contract

Use this skill when:
- Configuring gentle-shell models/providers (new model, free tier, provider routing)
- `/models` or `/model` does not show expected models after editing config
- `/reload` fails to pick up model/provider changes
- Setting up `enabledModels` filter for free/paid tiers
- Debugging why a model works as subagent but not as orchestrator

Do not use for: one-off model selection, generic Pi config, or editing SSOT without syncing runtime.

## Hard Rules

1. **Runtime files are authoritative**: Gentle-shell reads `~/.gentle-shell/agent/models.json` and `~/.gentle-shell/agent/settings.json` at process start. SSOT in `~/sysadmin/configs/gentle-shell-isolated/` is for version control only.
2. **Sync direction**: Edit runtime → test → copy to SSOT for persistence. Never edit SSOT alone and expect live change.
3. **`/reload` scope**: Recovers packages, extensions, themes, agents, subagents, MCP. Does NOT reload `models.json` or `settings.json` providers/enabledModels. Those require process restart (new window/tab).
4. **`enabledModels` is literal glob**: Pattern `provider-id/model-id`. No regex, no `**` across providers. `openrouter/**/*:free` only matches providers literally named `openrouter-*`. A provider named `openrouter-free` needs explicit entries: `openrouter-free/recursive/flint-v1.0:free`.
5. **Orchestrator vs subagent**: Subagents use `~/.gentle-shell/config/gentle-ai/models.json` (agent_model_profiles). Orchestrator uses `~/.gentle-shell/agent/models.json` + `enabledModels` filter. Both must include the model.

## Decision Gates

| Situation | Action |
| --- | --- |
| Model missing in `/models` | Check `enabledModels` in `settings.json` includes exact `provider/model` |
| Model in `/models` but not selectable as orchestrator | Verify model exists in `models.json` providers AND `enabledModels` |
| Model works as subagent (`/gentle:agents`) but not orchestrator | Add to `~/.gentle-shell/agent/models.json` provider, not just `upstream:gentle-ai/models.json` |
| Edited SSOT, change not live | Copy SSOT → `~/.gentle-shell/agent/` then restart gentle-shell |
| Added new provider | Add provider block to `models.json`, add each model to `enabledModels` in `settings.json` |

## Execution Steps

1. **Identify target**: Orchestrator (main `/model`) or subagent (`/gentle:agents`)?
2. **Edit runtime**:
   - Orchestrator: `~/.gentle-shell/agent/models.json` (add provider/models), `~/.gentle-shell/agent/settings.json` (add to `enabledModels`)
   - Subagent: `~/.gentle-shell/config/gentle-ai/models.json` (agent_model_profiles)
3. **Test**: Open new gentle-shell window → `/models` → verify model appears → `/model` → select
4. **Persist**: Copy changed files to `~/sysadmin/configs/gentle-shell-isolated/`
5. **Commit**: `git add` both runtime and SSOT, conventional commit

## Output Contract

Return:
- Files modified in `~/.gentle-shell/agent/` and `~/.gentle-shell/config/gentle-ai/`
- Files synced to `~/sysadmin/configs/gentle-shell-isolated/`
- Verification: new window shows model in `/models` and selectable in `/model`
- Git commit with conventional message

## References

- `assets/runtime-vs-ssot.md` — file mapping table
- `assets/enabledModels-glob.md` — pattern rules and examples
- `references/gentle-shell-reload-scope.md` — what /reload actually recovers