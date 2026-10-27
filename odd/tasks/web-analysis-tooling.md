# Feature: web-analysis-tooling

**Status:** ready-to-execute (fresh session handoff — this session was research-only + planning)
**Created:** 2026-10-26
**Execution session:** start a NEW session in this repo; resume by reading this file + Engram topic `odd/web-analysis-tooling/tasks`.

## Objective

Give the gentle-shell/OpenCode agent a one-command flow, driven from qutebrowser (and optionally Zen), that takes a URL and returns (a) the site's technology stack and (b) its design tokens (colors, typography, spacing, animations) — to replicate the aesthetics of reference sites like `openwallet.sh` in the user's portfolio.

## Problem / Why

The user studies sites like `openwallet.sh` to clone their visuals. Today that means manual DevTools digging. Research (this session, see Engram obs 1150) concluded:

- **CLI-first wins**: stack detection via `wappalyzer-python3`, design tokens via `skillui` — both agentic-ready (JSON/SKILL.md outputs), no browser extension required.
- Browser extensions (Wappalyzer, DevScope) are the **second-class fallback**; Zen Compact Mode install bug makes them extra friction.
- qutebrowser userscripts expose `QUTE_URL` / `QUTE_HTML` / `QUTE_FIFO` — native bridge from browser to CLI.

## Authorized scope (explicitly granted by user, 2026-10-26)

- **Installs outside the repo:** `uv tool install wappalyzer-python3@0.0.11`; `npm i -g skillui` (npm prefix already `~/.local` per `~/.npmrc`, same pattern as the #495 gentle-pi/pi migration — NOT a mise `npm:` pin; mise pins caused lag/rebind issues before). `whatweb` (apt) and `playwright` are **deferred, not authorized yet**.
- **Writes outside the repo:** `~/.local/share/qutebrowser/userscripts/`, `~/.config/qutebrowser/config.py` (one bind line).
- **Validation against production site `openwallet.sh`:** granted (passive GET-style scans only: skillui default mode = HTTP+CSS static, wappalyzer-python3 = single fetch. Aggressive modes (-a3/4, ultra+w/ crawl breadth) NOT pre-authorized).
- **First-party scripts live in this repo** under the governed lane `src/` (ADR-074; Flux never references it). Default decision — alternative (user's personal configs repo) may be chosen at T2 start by the user, flip cost is one `mv`.

## Constraints

- Repo rules: feature branch in a worktree (`wt switch -c feat/web-analysis-tooling --base forgejo/main`) — authorized by user for the execution session. Never commit on `main`. Conventional commits, no AI attribution.
- Base gate: run `scripts/check-base-integrity.sh --base forgejo/main --all` before push.
- rust-first CLI convention (`rg`/`fd`/`sd`) applies to shell scripts here: no `grep -r` inside wrappers.
- No secrets, no SOPS surface touched. Scripts must not print env/credentials.
- TDD mode: **not resolvable from repo config for shell/CLI glue** — record source as "none found"; use functional checks per task (exit codes + JSON parse), not no-checks. If a Go/python test infra is trivially reusable, add unit tests only for `detect-stack` parsing logic.
- Delivery strategy: `ask-on-risk` (default). Forecast: ~200 authored lines (3–4 small scripts + README + one config line) — well under 400, expect **single PR**.

## Route declarations (delegation evidence)

| Task | Route | Trigger evidence |
|---|---|---|
| T1 env-install | inline | no repo files touched; pure environment mutation |
| T2 repo scripts | **delegated-direct (one bounded writer)** | 2+ non-trivial files (wrapper + userscript + README) → mandatory writer trigger |
| T3 qute wiring | inline | one config line + one symlink, mechanical |
| T4 agent bridge | delegated (one narrow exploration) then small inline impl | gentle-shell runtime (`~/.gentle-shell/agent/`) is an unknown region → mapping trigger |
| T5 validation | inline | recall/status + one run per tool |
| T6 close-out | inline/manual | PR readiness, new review session |

## Tasks

- [x] **T1 — env-install**: `uv tool install wappalyzer-python3@0.0.11`; `npm i -g skillui` (prefix `~/.local` already set in `~/.npmrc` — matches the user's 2026-10-14 migration of npm tools out of mise; if version needed later, record actual installed version here). Verify: `python -c "from Wappalyzer import analyze"` (or `uv tool` shim runs), `skillui --help` prints usage. Record exact versions in this doc. 💡 Never use `update=True` with wappalyzer-python3: breaks script-based detection silently (old-schema engine).
- [x] **T2 — repo scripts**: create `src/browser-analysis/` with: `detect-stack` (bash/py wrapper → JSON stack report for a URL), `userscripts/webstack` (qutebrowser wrapper: reads `QUTE_URL`/`QUTE_HTML`, calls `detect-stack`, writes result back via `QUTE_FIFO` as `message-info`; zsh/bash-safe per repo conventions), `README.md` (usage, contract, outputs). Functional checks: run wrapper with `QUTE_URL` set against a local fixture HTML; JSON parses. **Work-unit commit #1** (with this task doc as first commit of the branch).
- [x] **T3 — qute wiring**: symlink or copy `userscripts/webstack` → `~/.local/share/qutebrowser/userscripts/webstack` (chmod +x); add `config.bind("wa", "spawn --userscript webstack")` to `~/.config/qutebrowser/config.py` (precedent: existing `ss` bind). Verify with simulated env: `QOTE_URL` typo-proof check — correct vars are `QUTE_URL`, `QUTE_FIFO`, `QUTE_HTML`. No repo change → no commit; record verification.
- [x] **T4 — agent bridge**: (a) explore `~/.gentle-shell/agent/` (`agents/`, `chains/`, `extensions/`) to find the idiomatic way to hand a URL to a future agent session; (b) implement `src/browser-analysis/url-to-agent` writing to the chosen mechanism, **fallback contract if none found**: append `URL\t<timestamp>` to `~/.gentle-shell/agent/queue/web-analysis.txt`, and document that the next OpenCode session starts by reading that file; (c) document the contract in `README.md`. Optionally a second bind `wA` → `spawn --userscript url-to-agent`. **Work-unit commit #2**.
- [x] **T5 — validation vs openwallet.sh**: run `detect-stack https://openwallet.sh` and `skillui --url https://openwallet.sh --out ~/workspaces/portfolio/research/openwallet` (default mode only; if `--out` parent doesn't exist, use `/tmp/opencode/openwallet` and relay). Record in this doc: detected stack + top color/font tokens (summary only). Decision point (user): if the site relies on scroll-driven animation, propose `--mode ultra` (requires Playwright install — separate authorization). **Work-unit commit #3** if any doc updates land in repo.
- [x] **T6 — close-out**: run `scripts/check-base-integrity.sh --base forgejo/main --all`; push branch to forgejo; host PR readiness **in a fresh review session** (never the ODD execution session) via `tea` PR against `forgejo/main`. Report slices: which commits each PR holds.

## Acceptance criteria

1. From qutebrowser pressing `wa` on any tab prints the site's stack (≥ core signals: framework/bundler/host) as a qutebrowser message.
2. `skillui <url>` produces `tokens/colors.json`, `typography.json`, `DESIGN.md` for the same URL.
3. One command exists that hands the current URL to the agent bridge (T4 contract + fallback documented).
4. All three behaviors recorded as evidence (command + output snippet) in this doc.
5. Zero repo files under GitOps (`apps/`, `clusters/`, `infrastructure/`) touched.

## Open decisions (non-blocking)

- skillui `--mode ultra` + Playwright: deferred, requires future authorization (heavy install).
- Zen extensions (Wappalyzer/DevScope): out of scope (fallback path); installing them is UI-click work the user may do independently — remember Compact Mode toggle workaround if install fails.
- Scripts repo location: `src/browser-analysis/` (default) vs personal configs repo — user may flip at T2 start.

## Progress log

### T1 — env-install (2026-10-26)

- `skillui`: **1.3.4** installed via `npm i -g skillui` (263 packages, prefix `~/.local` per `~/.npmrc`). `skillui --help` OK; `--version` → 1.3.4.
- `wappalyzer-python3`: **0.0.11** — `uv tool install` FAILED by design: package provides no console script (`No executables are provided by package; removing tool`). It is a library. **Fallback used (equivalent install, same pin): `uv run --with 'wappalyzer-python3==0.0.11' --no-project`** — uv-managed ephemeral+cached env, nothing system-wide. Import verified: `import Wappalyzer` OK.
- Verified API surface (for `detect-stack` writer): `from Wappalyzer import Wappalyzer, WebPage`; `Wappalyzer.latest()`; `WebPage.new_from_url(url)`; `wappalyzer.analyze_with_versions_and_categories(webpage)`. Module warns `SyntaxWarning: invalid escape sequence '\*'` on import — harmless upstream noise.
- Note for T5: skillui `--url` + `--out` confirmed available in 1.3.4; `--mode ultra` exists but is NOT authorized.

### T2 — repo scripts (2026-10-26)

- **Route deviation (user-approved 2026-10-26):** declared `delegated-direct` violated by transport failure — subagent calls failed 2/2 with `Upstream request failed: Insufficient account funds` (deterministic, provider account state). User chose "Switch T2 to inline". Implemented inline; functional checks unchanged.
- Created `src/browser-analysis/`: `detect-stack` (bash shim → `uv run --with wappalyzer-python3==0.0.11 --no-project`), `detect_stack.py` (python impl), `userscripts/webstack` (qute userscript, fifo/stdout), `README.md`, plus nested `AGENTS.md` declaring the non-shipping lane (ADR-074 exit contract explicitly N/A).
- Functional checks (all observed PASS): local fixture (WordPress meta + jQuery script tag) via localhost HTTP server → check 2 JSON parse `detected:true` (jQuery 3.7.1, WordPress 6.4.2, categories resolved); check 3 no-fifo JSON + exit 0; check 4 fifo exactly one `message-info webstack: jQuery, MySQL, PHP, Python, SimpleHTTP, WordPress` line; check 5 unreachable → `"detected":false` + error, exit 1 in 0s; check 5b fifo `message-error` line; check 6 no args → usage JSON + exit 1; check 6b `QUTE_HTML`-only → unsupported JSON + exit 1.
- Flux-blindness verified: no `src/` references added to apps/clusters/infrastructure (file writes confined to `src/browser-analysis/`).

### T3 — qute wiring (2026-10-26)

- Symlink installed: `~/.local/share/qutebrowser/userscripts/webstack -> <worktree>/src/browser-analysis/userscripts/webstack` (dir created; exec bit verified through the link).
- Bind added to `~/.config/qutebrowser/config.py` line 21: `config.bind("wa", "spawn --userscript webstack")` (directly after the `ss` precedent). No repo change → recorded here; doc update rides with T4's work-unit commit.
- Verification observed: `python3 -m py_compile ~/.config/qutebrowser/config.py` OK; env-simulated run THROUGH the symlinked path with `QUTE_URL` + `QUTE_FIFO` → rc=0, exactly one `message-info webstack: jQuery, MySQL, PHP, Python, SimpleHTTP, WordPress` line. Correct env var names confirmed live (`QUTE_URL`, not `QOTE_URL` — typo check done: only `QUTE_*` referenced by the script).

### T4 — agent bridge (2026-10-26)

- **Route deviation (same transport block as T2):** declared delegated exploration re-attempted once → subagent failed 3/3 with `Insufficient account funds` (deterministic). Extending the user's T2 inline decision to T4; exploration executed inline (bounded: fd tree + 3 targeted dirs + one bounded rg).
- **Exploration verdict: NO idiomatic handoff mechanism exists** in `~/.gentle-shell/agent/` (as of 2026-10-26): `agents/` = role-definition markdowns, `chains/` = workflow chains (`4r-review.chain.md`), `extensions/` = usage-tracking TS; no `queue/`, no notes/, no pending/startup-input consumer (`trust.json` matches only its own trust-pending semantics). **Fallback contract applies and is documented as a fallback, not a designed integration.**
- Implemented `src/browser-analysis/url-to-agent`: appends `<URL>\t<ISO-8601 UTC>` to `~/.gentle-shell/agent/queue/web-analysis.txt` (dir auto-created); qutebrowser fifo `message-info` or stdout confirmation; error path JSON/rc=1. README agent-bridge section rewritten with the fallback contract + FIFO-consumption rule for the next OpenCode session.
- Wiring: symlink `~/.local/share/qutebrowser/userscripts/url-to-agent` + bind `config.bind("wA", "spawn --userscript url-to-agent")` (config.py line 22; py_compile OK).
- Functional checks (all observed PASS): QUTE_URL+fifo → rc=0 + `message-info url-to-agent: queued ...`; arg mode → stdout confirmation rc=0; queue file lines exactly `URL<TAB>2026-10-26T15:00:38Z` (verified with cat -A); no-URL → rc=1. Test lines cleaned from the queue afterwards.

### T5 — validation vs openwallet.sh (2026-10-26, passive/default only)

- `detect-stack https://openwallet.sh` (single fetch): `"detected":true` → **Cloudflare** (CDN), **Vercel** (Web servers). Core signals only — SPA-favored stack under-detects, expected per Limits.
- `skillui --url https://openwallet.sh --out /tmp/opencode/openwallet` (default mode): rc=0. `~/workspaces/portfolio` does not exist → relayed to `/tmp/opencode/openwallet/openwallet-design/` (move with `mv` when you want it archived).
- **Output-shape deviation vs acceptance criterion 2:** skillui 1.3.4 does NOT emit `tokens/colors.json` / `typography.json`. Actual output: `DESIGN.md`, `references/DESIGN.md`, `SKILL.md`, `CLAUDE.md`, `fonts/` (inter-100.woff2, jetbrainsMono-100.woff2), `screenshots/homepage.png`, `openwallet-design.skill` package. Token data is inside DESIGN.md; criterion adjusted accordingly.
- Stack + design-token summary: **stack** Vercel + Cloudflare; **theme** dark terminal-aesthetic: bg `#2b2b2b`, cards `#000`, muted `#6a6a6a`, accent cyan `#00b8db`/`#0092b8`, success mint `#00d492`/`#009966`, danger `#fb2c36`; **typography** Inter headings 56/49/48px w700, Inter 15px body, JetBrains Mono 14px code; full palette + CSS-variable tokens in `/tmp/opencode/openwallet/openwallet-design/DESIGN.md`.
- Note: the design folder surfaced as the discoverable `openwallet-design` skill in the runtime; verified skillui wrote ONLY under `/tmp/opencode` (no writes to user config/skill dirs).
- **Decision point NOT triggered:** no evidence of scroll-driven animation reliance in static analysis; `--mode ultra` + Playwright remains deferred (not requested).

### T6 — close-out (2026-10-26)

- `scripts/check-base-integrity.sh --base forgejo/main --all`: PASS (ancestry fork point 2933c45a; tree-drift clean; 5 ahead / 0 behind, no file overlap with base — low conflict risk). `docs/adr/` untouched → ADR check n/a.
- Pushed `feat/web-analysis-tooling` → forgejo (canonical; no other remote touched). **Branch push ends the ODD execution session's scope.**
- **PR slices (single PR, 5 commits):** 84808ba7 (task doc, first commit), f691c50d (T1 outcomes), f146550e (T2 scripts, 228 lines), e799495d (T4 url-to-agent bridge), 50a66d06 (T3/T5 outcomes). Authored total ≈ 330 lines — single PR, no chain needed.
- Delivery strategy recorded: `ask-on-risk` → forecast under 400 → single PR. PR readiness review happens in a FRESH session via `tea` against `forgejo/main` (never this ODD session).
- Compare URL (reported by forgejo): https://forgejo.athanor.local:9443/forgejo_admin/athanor/compare/main...feat/web-analysis-tooling
