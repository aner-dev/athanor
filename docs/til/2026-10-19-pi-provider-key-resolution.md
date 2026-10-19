# TIL: a provider can vanish from the model list and the session silently falls back to a free model

- **Date:** 2026-10-19
- **Context:** `gentle-shell` sessions on this host pin `openrouter-inference-net/deepseek/deepseek-v4.1-flash` (fp8, `only: ["inference-net"]`, `allow_fallbacks: false`, `data_collection: "deny"`). The pin was configured, the routing was right, and the session still ran on a different, free, auto-routed model.

## What confused me

The provider looked configured everywhere: `models.json` had the block, `settings.json` had `defaultProvider` and `defaultModel`, and the `enabledModels` list carried the pinned id. Yet the sessions did not use it, and nothing failed.

The only clue was a line in the startup output:

```
Warning: No models match pattern "openrouter-inference-net/deepseek/deepseek-v4.1-flash"
```

which reads like noise, especially next to other startup warnings.

The cause is in `models.json`:

```json
"apiKey": "$OPENROUTER_API_KEY"
```

`models.json` expands `$NAME` from the environment. The variable was exported by the zshrc, so it existed in some shells and not in others — a non-interactive `pi -p`, a `cron` job, an agent's subagent, or any shell started from a session that predated the export. Without it, the provider produced no usable model, so it disappeared from the list, and `enabledModels` fell through to its next entry, the glob `openrouter/**/*:free`.

The fallback is the dangerous part: the session kept working, kept answering, kept passing its checks. It just stopped being the pinned, paid, fp8, no-data-collection route and became a free model on automatic routing.

## Root cause

Two separate gaps, one visible symptom:

1. **The credential was resolved from the environment.** A provider that needs a credential should read it from the credential store it belongs to, not from a variable that any process may or may not carry.
2. **`enabledModels` is a fallback chain, not a declaration.** Its second entry is a glob over every free OpenRouter model. When the first entry cannot resolve, the session degrades to it silently, and the degradation is invisible unless you read the warning.

`models.json` accepts three forms for a value: a literal, `$NAME`/`${NAME}` environment interpolation, and a leading `!command` whose stdout is the value (commands run at request time and are not cached). The third form removes the environment from the data path:

```json
"apiKey": "!/home/aner/bin/openrouter-key"
```

The helper reads the key from Pi's own credential store (`<agent-home>/auth.json`, mode 0600) and prints it. The provider then resolves in every context — interactive shell, `cron`, `pi -p`, subagent — with nothing exported and nothing committed.

The same run exposed the second problem with the old arrangement: the export lived in a dotfile whose source of truth is a repository with a public-mirror remote, so the key was one commit away from being permanent, and it also sat in the environment of every child process.

## What to do next time

1. **Read the startup warnings.** `No models match pattern` means a provider silently vanished; the session is running on the fallback entry of `enabledModels`, not on the pinned one.
2. **Verify resolution by effect, never by printing the value:**
   ```bash
   pi --list-models 2>&1 | grep -c "No models match pattern"   # 0 = resolved
   pi --list-models 2>&1 | grep openrouter-inference-net        # provider present
   ```
3. **Resolve credentials where they are stored.** Use the `!command` form pointing at a helper that reads the tool's own credential store, instead of an exported variable or a literal in a config file.
4. **Keep the key out of dotfiles and out of the environment.** One home, one read path, one rotation point.
5. **When a provider is pinned, treat a missing warning as a failed check.** A degraded fallback is not a passing session.

The full decision, with the rejected alternatives and the failure-mode table, is ADR-009 in the `sysadmin` repo (`~/sysadmin/docs/adr/009-openrouter-api-key-resolution.md`); the operating procedure is in `~/sysadmin/docs/guides/pi-openrouter-pin.md`.
