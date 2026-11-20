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
- **Only forensic trace in that snapshot**: session JSONL (`toolName:"web_search"`
  + the `**Providers used:**` line). Aggregation recipe (read-only):
  `jq -r 'select(.toolName=="web_search") | [.timestamp, .query] | @tsv'`
  over `/home/aner/.gentle-shell/agent/sessions/*/*.jsonl`.
- **CLOSURE (2026-11-19, supersedes the gap above)**: the agent is now watched.
  The `degradation-status` Gentle Shell extension records one line per
  `web_search` / `fetch_local` finalized call in
  `$XDG_STATE_HOME/agent-events/provider-choice.jsonl` (`{ts, tool, cwd, ok}` —
  no query text, no results) and paints the chosen provider in the TUI footer.
  `scripts/agent-fetch-report.sh` aggregates it into a local-vs-paid share with a
  verdict. First real measurement: **15 `web_search`, 0 `fetch_local`, 5 of them
  errored (0% local share)** — evidence that skill prose alone does not route.
  That measurement justified opt-in deterministic enforcement
  (`FETCH_LOCAL_ENFORCE=1`: block `web_search` only while the local stack answers,
  always fail open). See `docs/research/agentic-fetch-resilience.md` §Final verdict.

## What this slice covers (and what it doesn't)

- Covered: SearXNG-side presence/latency over time — `containers/fetch-stack/probe.sh`
  (daily cron, JSON-lines log, documented in `containers/fetch-stack/README.md`).
- Covered: local-first calling convention — `scripts/fetch.sh` + synced skill.
- ~~NOT covered (open): per-call logging of which provider the agent chose ...
  nothing yet watches the agent.~~ **CLOSED 2026-11-19**: the probe watches the
  engine *and* the extension watches the agent (`provider-choice.jsonl`);
  `degradation.jsonl` records successful downgrades with layer/provider/time,
  which is what the Quota-guard rule 2 always asked for. Still genuinely open:
  spend/quota dimension (Exa keyless has no local spend counter — account
  dashboard only).

## Unknowns (not established)

- `auth.json` contents (deliberately unopened); code suggests no search use.
- Whether `PI_CODING_AGENT_DIR` is exported for gentle-shell sessions.
- Possible `SEARXNG_BASE_URL`/key exports outside `~/.zshrc` (mise env blocks not exhaustively read).
- Real `usage.db` row counts (no execution in the research lane; inferred from absent writer).

## Appendix: inventory + runbook (for future agents)

Everything a later session needs to answer search questions without re-discovering it.

### Endpoint + port inventory (workstation `athanor-node-01`)

| What | Address | Comes from | Notes |
|---|---|---|---|
| SearXNG (L3) | `127.0.0.1:8080` | podman `searxng` | OpenRC `fetch-stack` service; `:8080` all-interfaces by design |
| CRW (L2) | `127.0.0.1:3001` | podman `crw` | `:3000` reserved by the forgejo kubectl port-forward — do not "fix" back |
| OpenBao (secrets plane) | `https://bao.athanor.local` | `HTTPRoute openbao` (declarative) | route first: no port-forward, no `-k`. The loopback `127.0.0.1:8200` only works behind a manual `kubectl port-forward` and is break-glass. `bao:auth` pop-up flow; unrelated to search but adjacent |
| Agent call log (this slice) | `$STATE/fetch-stack/calls.log` | `scripts/fetch.sh` | one JSON line per invocation (see Metrics) |
| Engine probe log | `$STATE/fetch-stack/engine-probe.log` | `probe.sh` + daily cron | T4 feed; install cron post-merge |
| Pi sessions (forensic) | `/home/aner/.gentle-shell/agent/sessions/*/*.jsonl` | Pi runtime | `toolName:"web_search"` + `Providers used:` line |
| Pi web cache | `/home/aner/.gentle-shell/agent/web-search-cache/` | `pi-web-access` | 1h TTL, fetches only — NOT a ledger |
| LLM usage DB | `~/.local/share/llm-usage/usage.db` via `~/bin/llm-usage` | sync scripts | no `gentle-shell` writer; no tool/search dimension |

`$STATE` = `${XDG_STATE_HOME:-$HOME/.local/state}`.

### Runbook (copy-paste)

- Status: `rc-service fetch-stack status` (rootless; no sudo needed)
- Full cycle (needs root): `doas rc-service fetch-stack restart`
- Smoke: `containers/fetch-stack/smoke.sh` (override `CRW_URL`/`SEARXNG_URL`)
- One-shot probe: `containers/fetch-stack/probe.sh` (or `PROBE_LOG=<tmp> probe.sh`)
- Agent search: `scripts/fetch.sh search "q"` / `scripts/fetch.sh scrape URL`
- Count my past searches: `jq -r 'select(.toolName=="web_search")' /home/aner/.gentle-shell/agent/sessions/*/*.jsonl | jq -s length`
- Per-engine rollup: `jq -s 'group_by(.engine) | map({engine: .[0].engine, runs: length, hits: map(select(.results > 0)) | length})' $STATE/fetch-stack/engine-probe.log`
- Call-volume rollup: `jq -s 'group_by(.cmd) | map({cmd: .[0].cmd, calls: length, ok: map(select(.exit == 0)) | length, p50_ms: (map(.latency_ms) | sort | .[length/2 | floor])})' $STATE/fetch-stack/calls.log`

### Q&A for future agents

- "How do I search the web?" → `scripts/fetch.sh search --content "q"` first: one call returns results with extracted markdown (CRW `/v1/search` + `scrapeOptions`), deduplicated by normalized URL, budget-zero. Raw `curl` to `:8080`/`:3001` only if the script cannot run. `web_search` (Exa) is the paid fallback — with `FETCH_LOCAL_ENFORCE=1` it is blocked automatically while the local stack answers. `scripts/agent-fetch-report.sh` tells you whether the preference is being followed.
- "Did we exceed any quota?" → check `calls.log` volume vs `engines.md` starting thresholds (Mojeek ~112/24h, Brave API ≤33/day); Exa spend needs the account dashboard — nothing local tracks it.
- "Is an engine blocked?" → today's `engine-probe.log` tail + the T4 curves once they exist. Single zeros mean nothing; streaks mean blocking.
- "Where would a search key go?" → `web-search.json` (absent = keyless) or the env names in this doc. Never invent one; funding/miniting is a human ceremony.
