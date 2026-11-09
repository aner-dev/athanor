# Gentle-shell search observability (research, 2026-11-09)

How `web_search` actually routes in this setup, what usage telemetry exists for it
(none), and what now covers the gap. Evidence-first: every claim cites `path:line`.
Secret NAMES only — no values anywhere in this document.

## How gentle-shell uses Exa (the answer)

- `web_search` is not a Pi builtin and not per-model: it comes from the
  `pi-web-access` npm extension, registered as a package
  (`~/.gentle-shell/agent/settings.json:6`; SSOT copy
  `~/sysadmin/configs/gentle-shell-isolated/settings.json:3-12`; v0.47.0).
- Provider selection is a config field defaulting to `auto`
  (`web-tool-core.ts:219`); no `web-search.json` exists under `/home/aner`, so
  nothing pins a provider → `auto`.
- Here `auto` = **Exa, keyless via Exa MCP** (`README.md:45`: "no API keys";
  subscription-OpenAI/Codex branch needs model auth this setup doesn't use).
  Observed by effect, not just docs: session JSONL tool results carry
  `**Providers used:** Query 1: exa` (two sessions sampled 2026-11-07/09).
- **SearXNG is NOT wired into `web_search`**: no `searxngBaseUrl` anywhere, no
  `SEARXNG_BASE_URL` in `~/.zshrc`. The podman stack is reachable only by agents
  that read the `fetch-strategy` skill (now pointing at `scripts/fetch.sh`).

## Where a search key would live (names only)

- `web-search.json` in the Pi agent home (`web-tool-core.ts:50,144-145` → would land
  at `/home/aner/.gentle-shell/agent/web-search.json`). **Absent** → keyless.
- Field names: `exaApiKey`, `braveApiKey`, `tavilyApiKey`, `searxngBaseUrl`, …
  (`README.md:714`); values via `$ENV` / `!command` inside that file (`:714-728`).
- Env names honored instead: `EXA_API_KEY`, `SEARXNG_BASE_URL`, `BRAVE_API_KEY`,
  `TAVILY_API_KEY`, `JINA_API_KEY` (`README.md:849`). None exported in this shell.
- `auth.json` is the *inference*-key plane (sysadmin ADR-009); search keys are separate.

## What observability exists TODAY

- **LLM tokens**: `~/bin/llm-usage` over `~/.local/share/llm-usage/usage.db`
  (`today|week|month|session|alert` with ntfy at 80% of the OpenRouter limit).
  **Gap inside the gap**: the schema declares a `'gentle-shell'` source
  (`init-llm-usage-db.sh:13`) but **no writer ever emits it** — Pi token usage is
  only reconstructable by scraping session JSONL. Cluster `llm_usage_*` series
  are empty in practice (`count(...)=0`), tracked open in `TODO.md:42`.
- **`web_search` calls: nothing durable.** No counter, log, dashboard, or budget:
  contract label sets have no tool/provider dimension
  (`docs/conventions/llm-usage-tracking.md:164-169`); no search rule in
  `llm-usage-rules.yaml`; the extension cache (`web-search-cache/`, 1h/128-entry)
  retains fetches, not searches (grep `"type":"search"` → no matches); the
  skill's Quota-guard "log the event" rule names no sink.
- **Only forensic trace**: session JSONL (`toolName:"web_search"` + the
  `**Providers used:**` line). Aggregation recipe (read-only):
  `jq -r 'select(.toolName=="web_search") | [.timestamp, .query] | @tsv'`
  over `/home/aner/.gentle-shell/agent/sessions/*/*.jsonl`.

## What this slice covers (and what it doesn't)

- Covered: SearXNG-side presence/latency over time — `containers/fetch-stack/probe.sh`
  (daily cron, JSON-lines log, documented in `containers/fetch-stack/README.md`).
- Covered: local-first calling convention — `scripts/fetch.sh` + synced skill.
- NOT covered (open): per-call logging of which provider the agent chose, 429s
  taken, and any spend/quota dimension — locally and in-cluster. That is the
  `T-OBS` open task in `odd/tasks/fetch-observation.md:25`. The probe watches the
  engine; nothing yet watches the agent.

## Unknowns (not established)

- `auth.json` contents (deliberately unopened); code suggests no search use.
- Whether `PI_CODING_AGENT_DIR` is exported for gentle-shell sessions.
- Possible `SEARXNG_BASE_URL`/key exports outside `~/.zshrc` (mise env blocks not exhaustively read).
- Real `usage.db` row counts (no execution in the research lane; inferred from absent writer).
