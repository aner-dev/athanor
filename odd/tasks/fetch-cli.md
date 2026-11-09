# feat/fetch-cli — `fetch` wrapper CLI (L0→L3) + skill sync

One-command local-first web fetching for agents: `scripts/fetch.sh` implements cache → CRW → SearXNG with the paid path hard-disabled, so a worker never has to hand-roll curl or say "out of Exa". Skill `fetch-strategy` synced to the same endpoints.

## Specs (operator's words, verbatim)

- S1: "ahora, necestiamos algun cambio en el harness del homelab? como se que los agentes saben usar ese podman en vez de decir 'me quede sin Exa web search!'"
- S2: choice "Skill + wrapper CLI" (value `skill-cli`) — skill sync PLUS a `fetch` CLI implementing L0→L4 so agents call one command.
- S3 (proven runtime this session): SearXNG `127.0.0.1:8080`, CRW `127.0.0.1:3001` (`:3000` held by the forgejo port-forward); both smoke green; OpenRC service proven via `restart` → `[ ok ]` → `status: started`.

## Objective

Agents call `scripts/fetch.sh search|scrape` and get local answers or a clean failure; the skill points at the real endpoints. Paid APIs unreachable from v1 (budget-zero enforced in code, not just doctrine).

## Scope / constraints

- Workstation lane only (podman rootless). No cluster, no Flux, no manifests.
- Secrets: names only in repo. No values, ever.
- Commits `git commit -S -s`, Conventional Commits, no AI trailer. Branch `feat/fetch-cli` (worktree `homelab.feat-fetch-cli`, base `forgejo/main`).
- TDD: enabled, source repo-convention (`tests/scripts/test-*.sh` from root), runner `bash tests/scripts/test-fetch.sh`. Deps for tests: `curl`, `jq`, `python3` (stub servers).
- Route: writer for T1 (new behavior unit: script + test, test-first, keeps parent thin; long-session backstop also fired), inline for T2 (docs-only, disjoint surface ` .agents/skills/`).

## CLI contract (frozen — writer implements exactly this)

- Path `scripts/fetch.sh`, executable, `#!/usr/bin/env bash`, `set -euo pipefail`, shellcheck-clean. Deps: `curl`, `jq` only.
- `fetch.sh search "query"` → stdout JSON `{"query":..., "results":[{"title","url","content"}]}` sliced from SearXNG `format=json`. Exit 0 if ≥1 result, else exit 1.
- `fetch.sh scrape URL` → stdout JSON `{"url":..., "markdown":...}` from CRW `/v1/scrape`. Exit 0 if markdown non-empty, else exit 1.
- Layer order + cache: file cache `${FETCH_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/fetch-stack}` (URL/query hash key, 24h TTL). `search`: cache → SearXNG. `scrape`: cache → CRW.
- Env: `SEARXNG_URL` (default `http://127.0.0.1:8080`), `CRW_URL` (default `http://127.0.0.1:3001`), `FETCH_TIMEOUT` (default 30), `FETCH_CACHE_DIR`.
- Paid path: v1 has none. On all-local-exhausted, exit 1 with stderr `all local layers exhausted; paid path requires explicit budget (see fetch-strategy skill)`. No `--paid` flag in v1.
- Metrics: every invocation appends one JSON line to `${FETCH_LOG:-$STATE_HOME/fetch-stack/calls.log}` — `{ts, cmd, arg, layer (L0/L2/L3), results (count or md chars), latency_ms, exit}`. Logging never fails the call (`|| true` + `mkdir || return 0`).
- Usage errors → exit 2 with stderr usage.
- Tests `tests/scripts/test-fetch.sh` (house pattern: mktemp fixtures, `ok`/`bad` counters, `RESULT:` line): stub SearXNG + CRW via `python3 -m http.server`-style canned JSON on ephemeral ports; cases: search hit (exit 0 + result fields), search empty (exit 1), scrape hit (exit 0 + markdown), CRW down (exit 1), cache hit with servers killed (exit 0, proves cache), env override respected, no-args (exit 2). RED observed before GREEN.

## Tasks

- [x] T1 (S2): CLI + tests per contract above — DONE inline (writer delegation refused by runtime; frozen contract kept). Evidence: RED observed (missing script, exit 1), GREEN 8/8 exit 0, shellcheck clean, live wiring vs real stack proven.
- [x] T2 (S1+S2): sync `fetch-strategy` SKILL.md (+ `references/engines.md` if touched) with real endpoints, `scripts/fetch.sh` as primary caller, `:3000`-reserved note, smoke pointer — DONE inline.
- [x] T3: focused checks (shellcheck, test run, live smoke vs real stack) + work-unit commit + base integrity + push + PR (gt flow, template body, `type:feature`) — DONE as PR #355, merged 2166341a.
- [x] T4: full test pass + mini-T6 drill + metrics documentation (this slice, PR docs/).

## Log

L1: 2026-11-09 — operator asked verbatim S1 (harness gap: agents don't know the podman stack vs "out of Exa"), confirmed the gap by grep (skill has `<SEARXNG_URL>` placeholder, no CRW endpoint anywhere), offered skill-only vs skill+CLI, accepted S2 `skill-cli`. Worktree `feat/fetch-cli` created via `wt switch --create feat/fetch-cli --base forgejo/main`. Route per task recorded above.
L2: 2026-11-09 — writer delegation refused twice by the runtime (first: missing `## Allowed edit surfaces` heading; second: unit lacks backstop/spec-line, instructed to write inline, no retry). T1 goes inline with the frozen contract unchanged; skill sync (T2) stays separate and follows the same contract.
L3: 2026-11-09 — PR #355 merged (2166341a). Full module test pass same day, all green (see Metrics).

## Metrics (2026-11-09, post-merge, operator workstation)

Unit + smoke (hermetic where marked):

| Check | Result | Time |
|---|---|---|
| `bash tests/scripts/test-fetch.sh` (stub servers) | 8/8 pass, exit 0 | 0.64s |
| `containers/fetch-stack/smoke.sh` (live stack) | SMOKE GREEN, exit 0 | 1.06s |
| `shellcheck -S warning` on both scripts | CLEAN | — |
| `rc-service fetch-stack status` | `started`, exit 0 | — |
| cron `@reboot` fallback | present (1 line) | — |

Mini-T6 drill (real queries, `fetch.sh` only, isolated cache dir, no `web_search`):

| Query | Cold (L3) | Repeat (L0) | Results |
|---|---|---|---|
| SearXNG settings.yml limiter | 1018ms, exit 0 | 8ms, exit 0 | 37 |
| Cilium Gateway API TLS route | 896ms, exit 0 | 9ms, exit 0 | 34 |
| Podman 5.6 release notes | 1131ms, exit 0 | 9ms, exit 0 | 36 |
| L2 scrape (top Q1 URL, github) | 779ms, exit 0 | — | 29479 chars md |

Hit-rate: L3 3/3 cold, L0 3/3 repeat (~100x faster). No paid calls made (v1 has no paid path). Freshness boundary not stressed (all queries had indexed answers); weeks-long T4/T5 observation per `fetch-resilience.md` still pending.
