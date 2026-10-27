# enabledModels Glob Pattern Rules

## Pattern Syntax

`enabledModels` is a list of **literal glob strings**: `provider-id/model-id`

- `provider-id` = exact provider key from `models.json` (e.g., `openrouter-deepinfra`, `openrouter-free`)
- `model-id` = exact model `id` from that provider's models array
- **No regex**, no `**` across provider boundaries

## Correct Examples

```json
"enabledModels": [
  "openrouter-deepinfra/deepseek/deepseek-v4.1-flash-1017",
  "openrouter-free/recursive/flint-v1.0:free",
  "openrouter-free/minimax/minimax-m3.1-flash:free"
]
```

## Incorrect (Does Not Work)

```json
"enabledModels": [
  "openrouter/**/*:free",           // ❌ No cross-provider glob
  "openrouter-free/**",             // ❌ No trailing glob
  "*/recursive/flint-v1.0:free"     // ❌ No leading glob
]
```

## Why `openrouter/**/*:free` Failed

Provider keys are: `openrouter-deepinfra`, `openrouter-inference-net`, `openrouter-relace`, `openrouter-free`, etc.

The pattern `openrouter/**/*:free` only matches a provider literally named `openrouter` (which doesn't exist). It does NOT match `openrouter-free`, `openrouter-deepinfra`, etc.

## Adding a New Free Model

1. Add provider `openrouter-free` in `models.json` (or use existing)
2. Add model to that provider's `models` array
3. Add explicit entry to `enabledModels`: `"openrouter-free/recursive/flint-v1.0:free"`