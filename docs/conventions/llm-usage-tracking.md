# LLM Usage Tracking & Model Selection Conventions

## Purpose
This document records the *decisions* behind LLM model routing, the cost *rule* used to compare endpoints, and the usage-tracking/notification setup for the homelab agentic workflow (Gentle‑shell/Pi + OpenCode). It deliberately does **not** duplicate rotating prices or per-endpoint numbers: those live in the sysadmin guide (`~/sysadmin/docs/guides/pi-openrouter-pin.md` §3) and are re-measured before every decision. Prices change; this document must not rot into a lie.

## 1. Model Routing Has Three Layers

| Layer | File | Owns | Notes |
|-------|------|------|-------|
| 1 — Catalogue | `~/sysadmin/configs/gentle-shell-isolated/models.json` | Model definitions only: provider, model id, base URL, guards | Owns **no** default. The **only shared file**: `pi-config:apply` copies it to **both** homes |
| 2 — Default | `~/.gentle-shell/agent/settings.json` **and** `~/.pi/agent/settings.json` | `defaultProvider` + `defaultModel`, **per home** | Frozen into the running session at launch |
| 3 — Profile | `~/.gentle-shell/config/gentle-ai/profiles.json` **and** `~/.pi/gentle-ai/profiles.json` | The active profile's `orchestrator` entry | What `/gentle:profiles` shows; an apply writes it into layer 2 |

There are **two homes**, and they are not the same Pi: gentle-shell runs from `~/.gentle-shell/agent`, a plain `pi` invocation from `~/.pi/agent`. Editing one changes nothing about the other, and `~/sysadmin/configs/` — not either home — is the source of truth: hand-editing a live home is work the next `mise run pi-config:apply` reverts.

Two consequences:

- Adding a provider or pin to `models.json` changes **no** default. Layer 2 must be written explicitly (a profile apply, or the sysadmin `pi-config:apply`).
- A pin declared in `models.json` is **not selectable** unless it is also listed in `enabledModels`: the native `/model` picker is scoped by `enabledModels`, while `/gentle:models` reads `models.json` directly — so the two views legitimately disagree.

## 2. The Cost Rule

Cost per 1M output tokens:

```
cost = R x (c x cache_read + (1 - c) x prompt) + completion
```

where `R` = prompt:output ratio and `c` = cache-hit fraction. Any "% cheaper" claim quoted without `R` and `c` is meaningless.

Crossover rule on a fixed snapshot: for the `-1017` snapshot, DeepInfra is cheaper than InferenceNet **iff `c > 78%`**. Because DeepInfra also carries the cheaper completion, output-heavy work (`R` ≈ 20) is always cheaper on DeepInfra. Measured real orchestrator session: `R = 126.6`, `c = 97.8%` → DeepInfra $0.047 vs InferenceNet $0.086 per 1M output tokens (45 % cheaper, ~1.8× slower).

Prices must be re-measured before any decision; see the sysadmin guide §3 for current per-endpoint numbers. All paid pins are ZDR-verified and carry `max_price` guards, so a promo ending fails loudly instead of silently doubling cost.

## 3. Usage Tracking Infrastructure
- A unified SQLite database (`~/.local/share/llm-usage/usage.db`) stores events from:
  - OpenCode (native usage table).
  - OpenRouter (polled via `/auth/key` every 6 h).
- Schema includes: `timestamp`, `source` (`opencode` | `openrouter-api`), `session_id`, `project_id`, `provider`, `model`, token breakdowns (`input`, `output`, `reasoning`, `cache_read`, `cache_write`, `total_tokens`), `cost_usd`, and optional `metadata_json`.
- Indexes on `timestamp`, `source`, `session_id`, `model`, `provider`.
- Views `daily_usage` and `session_usage` for quick aggregation.
- CLI tool `~/bin/llm-usage` provides commands:
  - `today`, `week`, `month` – usage breakdown.
  - `top-sessions [N]`, `top-models [N]`.
  - `alert` – checks daily spend against limit and sends ntfy notification if >80 %.
  - `sync` – runs both synchronization scripts.
  - `init` – initializes the database (run once).
- A cron job (`0 */6 * * * ~/bin/sync-opencode-usage.sh && ~/bin/sync-openrouter-usage.sh && ~/bin/llm-usage alert`) keeps data current and sends alerts.

## 4. Notification Integration
- The ntfy app is declared in `apps/observability/ntfy/` and reconciled with the rest of `apps/`; its alerting-plane credentials are SOPS-encrypted, which ADR-029 and ADR-071 (Option A) require — do not migrate them to ExternalSecret. Check pod readiness on the cluster before relying on delivery.
- The following steps wire the OpenRouter webhooks into it:
  1. Test the topic: `curl -s -d "🧪 Test" https://ntfy.sh/<TU_TOPIC>`.
  2. In OpenRouter UI → Settings → Notifications → Add webhook with URL `https://ntfy.sh/<TU_TOPIC>` and select events `usage_limit_reached` and `daily_spend_limit_reached`.
  3. Alerts will be sent to the chosen ntfy topic when daily spend exceeds 80 % of the configured limit (default $10).

## 5. Agent‑Level Configuration

The active profile's `orchestrator` entry (layer 3) is the orchestrator pin; no other default is declared anywhere else.

| Pin | Model / variant | Why it exists |
|-----|-----------------|---------------|
| `openrouter-deepinfra` | deepseek-v4.1-flash-1017 fp8, cache_read $0.00294/M | Orchestrator default: best on cache-heavy session shape |
| `openrouter-sail-research` | same model, fp4, completion $0.150/M | Worker: cheapest output |
| `openrouter-inference-net-1017` | -1017 snapshot, 393k max output | Alternative orchestrator for low-cache sessions |
| `openrouter-relace` | -1017 snapshot, 943k max output | One enormous single response |
| `openrouter-open-inference-glm` / `openrouter-relace-glm` | GLM 5.3 Flash, $0.0052/M input, $0.1985/M output | Non-DeepSeek reasoning alternative |
| `openrouter-glm-wafer` | GLM 5.3 Flash nvfp4 | Kept **only** for nvfp4 precision; cache read $0.073/M is the worst in the field |
| `openrouter-meta` | muse-spark-1.3-contributor | Explore (read-only) |

**Reasoning-effort clamp:** `deepseek-v4.1-flash-1017` exposes only `none`/`low`/`high`/`max`, so `thinking: medium` is silently clamped. Use `high` or `low` and expect no error.

**Editorial guard:** a profile entry whose provider is absent from `models.json` is accepted without a warning, and applying it writes an unresolvable `defaultProvider` — after which Pi falls through to the next `enabledModels` pattern, i.e. free models, silently. `mise run pi-config:check` now fails on that.

### OpenCode is configured separately

OpenCode does not read any of the above. Its model choice lives in `~/.config/opencode/opencode.json`, and the OpenCode Zen free tier (OAuth) currently serves `deepseek-v4.1-flash-free` and `glm-5.3-flash-free` — free, but under Zen's own data policy. The `muse-spark-1.3-contributor-free` model that older notes reference was **retired from the Zen catalogue**; any config still naming it will fail. Do not assume the Pi pins and the OpenCode models track each other.

## 6. Workload → Pin

| Workload | Shape | Pin |
|----------|-------|-----|
| Orchestrator | cache-heavy, `R` high | `openrouter-deepinfra` |
| Worker / sub-agents | output-heavy | `openrouter-sail-research` |
| Explore (read-only) | many small reads | `openrouter-meta` |
| One enormous single response | output beyond the 393k cap of the `-1017` pins | `openrouter-relace` |

## 7. How to Verify

1. `mise run pi-config:check` — drift **and** reference resolution.
2. `mise run pi-config:refs` — references alone.
3. `pi --list-models 2>&1 | grep -c 'No models match pattern'` — must print `0`.
4. A session's provider is fixed at launch: a default change only affects the **next** session, so verify in a fresh one.

## Related Files
- `~/sysadmin/configs/` — provider/pin definitions; applied with `mise run pi-config:apply`.
- `~/sysadmin/docs/guides/pi-openrouter-pin.md` — canonical decision guide and current per-endpoint prices (§3).
- `~/sysadmin/docs/guides/` — sysadmin guides directory; the pin guide above is the authoritative member for routing.
- `~/bin/init-llm-usage-db.sh`
- `~/bin/sync-opencode-usage.sh`
- `~/bin/sync-openrouter-usage.sh`
- `~/bin/llm-usage`
- Cron entry: `0 */6 * * * ~/bin/sync-opencode-usage.sh && ~/bin/sync-openrouter-usage.sh && ~/bin/llm-usage alert`
- `~/.gentle-shell/agent/{models,settings,subagents}.json` — gentle-shell home
- `~/.pi/agent/{models,settings,subagents}.json` — standalone Pi home
- `~/.gentle-shell/config/gentle-ai/profiles.json`, `~/.pi/gentle-ai/profiles.json` — agent profiles
- `apps/observability/ntfy/` — notification destination (SOPS credentials)
- `~/.config/opencode/opencode.json`
- `~/.local/share/llm-usage/usage.db`

---
*Changelog: 2026-10-22 — corrected model routing to the three-layer model (models.json / settings.json / profiles.json) and replaced the stale free-tier selection, old price table and agent configuration with the current ZDR-verified pins, the cost formula plus crossover rule, and workload-shaped routing; removed the `~90 % cache-hit / ~$0.22/day` estimate, which under-reported measured cost roughly 3×.*
