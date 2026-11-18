# What /reload Actually Recovers

## Recovers (hot-reload)

- Packages (`npm:gentle-pi`, `npm:gentle-engram`, etc.)
- Extensions (enabled/disabled, load order)
- Theme + TUI mode
- Built-in extensions (`-builtin:codemode`)
- Agent/subagent definitions (`subagents.json`)
- MCP adapter config
- Retry settings
- npm command wrapper

## Does NOT Recover (requires process restart)

- `models.json` — provider definitions, model specs, routing config
- `settings.json` → `enabledModels`, `defaultProvider`, `defaultModel`, `defaultThinkingLevel`
- `upstream:gentle-ai/models.json` — agent model profiles (subagent assignments)
- `upstream:gentle-ai/settings.json` — agent settings
- API keys (read from file references at startup)

## Why

These files are read once at `gentle-shell` process initialization to build the provider registry and model catalog. The catalog is not rebuildable at runtime because it involves async API key resolution, compatibility validation, and routing table construction.

## Workaround

Open a new gentle-shell window/tab (new process). Or restart the entire shell session.

## Verification Checklist After Config Change

1. Edit runtime files (`~/.gentle-shell/agent/`)
2. Open **new** gentle-shell window
3. `/models` → model appears in list
4. `/model` → model selectable as orchestrator
5. `/gentle:agents` → model selectable for subagents (if in agent profiles)
6. Copy to SSOT, commit