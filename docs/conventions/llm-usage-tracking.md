# LLM Usage Tracking & Model Selection Conventions

## Purpose
This document records the decisions made regarding LLM model selection, cost tracking, and notification integration for the homelab agentic workflow (Gentle‑shell/Pi + OpenCode). It serves as a reference for current and future agents to understand the curated context and maintain consistency.

## Decisions Summary (Session: 2026-10-18)

### 1. Model Selection & Cost Analysis
- **DeepSeek v4.1 Flash (paid)**
  - Pricing on OpenRouter: `$0.04/M input`, `$0.144/M output`, **cache‑read $0.0016/M** (confirmed via `/v1/models`).
  - Typical usage pattern: ~90 % cache‑hit, ~40 M total tokens/day → estimated cost **≈ $0.22/day**.
  - With a $20 budget → ~90 days (≈ 3 months) of operation at this intensity.
  - Chosen for planning, high‑reasoning tasks, and as the primary model when a paid tier is acceptable.

- **Nemotron 3 Ultra 550 B (free)**
  - Pricing: `$0` for input, output, and cache (free tier).
  - Context window: 1 M tokens.
  - Strong reasoning capabilities, suitable for all agentic workflows when zero cost is required.
  - Selected as the default model for Gentle‑shell and for all sub‑agents when operating under a strict $0 budget.

- **OpenCode Zen Tier (free via OAuth)**
  - Provides free access to `deepseek-v4.1-flash` and `glm-5.3-flash` (and other models) without direct payment.
  - Used as the primary model in OpenCode for execution, with lenses of review set to `glm-5.3-flash`.

### 2. Usage Tracking Infrastructure
- A unified SQLite database (`~/.local/share/llm-usage/usage.db`) stores events from:
  - OpenCode (native usage table).
  - OpenRouter (polled via `/auth/key` every 6 h).
- Schema includes: `timestamp`, `source` (`opencode` | `openrouter-api`), `session_id`, `project_id`, `provider`, `model`, token breakdowns (`input`, `output`, `reasoning`, `cache_read`, `cache_write`, `total_tokens`), `cost_usd`, and optional `metadata_json`.
- Indexes on `timestamp`, `source`, `session_id`, `model`, `provider`.
- Views `daily_usage` and `session_usage` for quick aggregation.
- CLI tool `~/bin/llm-usage` provides commands:
  - `today`, `week`, `month` – usage breakdown.
  - `top-sessions [N]`, `top-models [N]`.
  - `alert` – checks daily spend against limit and sends ntfy notification if >80 %.
  - `sync` – runs both synchronization scripts.
  - `init` – initializes the database (run once).
- A cron job (`0 */6 * * * ~/bin/sync-opencode-usage.sh && ~/bin/sync-openrouter-usage.sh && ~/bin/llm-usage alert`) keeps data current and sends alerts.

### 3. Notification Integration (Pending)
- The ntfy server is currently being deployed in the `feat/ntfy` worktree; the pod is not yet Ready.
- Once the ntfy pod is Ready, the following steps will activate alerts:
  1. Test the topic: `curl -s -d "🧪 Test" https://ntfy.sh/<TU_TOPIC>`.
  2. In OpenRouter UI → Settings → Notifications → Add webhook with URL `https://ntfy.sh/<TU_TOPIC>` and select events `usage_limit_reached` and `daily_spend_limit_reached`.
  3. Alerts will be sent to the chosen ntfy topic when daily spend exceeds 80 % of the configured limit (default $10).

### 4. Agent‑Level Model Configuration
- **Gentle‑shell (Pi)**
  - `defaultProvider`: `openrouter`
  - `defaultModel`: `nvidia/nemotron-3-ultra-550b-a55b:free` (can be overridden to `deepseek/deepseek-v4.1-flash` for paid usage).
  - All sub‑agent profiles in `subagents.json` point to the free Nemotron 3 Ultra model (effort `high` for explore/worker, `low` for others).
- **OpenCode**
  - Primary model: `opencode/deepseek-v4.1-flash` (free via zen OAuth).
  - Agents `gentleman` and `gentle-ai-worker` use the same model.
  - Exploration/general agents and all review lenses use `opencode/glm-5.3-flash`.

### 5. When to Use Which Model
- **Zero‑budget requirement**: Stay with Nemotron 3 Ultra 550 B (free) in Gentle‑shell and the free zen models in OpenCode.
- **Paid tier acceptable**: Switch Gentle‑shell default to `deepseek/deepseek-v4.1-flash` (or keep it free and invoke the paid model explicitly for high‑reasoning sessions). The cost remains low thanks to high cache‑hit rates.
- **Maximum reasoning / long context**: Both models offer ~1 M token context; choose based on budget and desired performance ceiling.

## How to Maintain This Context
- This file (`docs/conventions/llm-usage-tracking.md`) is the source of truth.
- Any future change to model selection, pricing, tracking schema, or notification integration must be documented here and reflected in the relevant configuration files (`models.json`, `subagents.json`, `settings.json`, `opencode.json`, tracking scripts, and cron).
- When onboarding a new agent or revisiting an existing one, consult this document to ensure the curated context is applied consistently.

## Related Files
- `~/bin/init-llm-usage-db.sh`
- `~/bin/sync-opencode-usage.sh`
- `~/bin/sync-openrouter-usage.sh`
- `~/bin/llm-usage`
- Cron entry: `0 */6 * * * ~/bin/sync-opencode-usage.sh && ~/bin/sync-openrouter-usage.sh && ~/bin/llm-usage alert`
- `~/.pi/agent/models.json`
- `~/.pi/agent/subagents.json`
- `~/.pi/agent/settings.json`
- `~/.config/opencode/opencode.json`
- `~/.local/share/llm-usage/usage.db`

---
*Last updated: 2026-10-18*