# browser-analysis — one-command site stack + design tokens

Two local commands answer "what is this site made of, and what does it look
like" for a URL, so an agent (or you) can replicate the aesthetics of
reference sites.

## Quick path

```bash
# technology stack (JSON)
src/browser-analysis/detect-stack https://example.com

# design tokens (colors / typography / spacing) → tokens + DESIGN.md
skillui --url https://example.com --out /tmp/opencode/example
```

From qutebrowser, `wa` on any tab shows the stack as a message (see
Install below).

## Contract

| Command | Input | Output | Exit 0 | Exit 1 |
|---|---|---|---|---|
| `detect-stack URL` | a URL (one fetch) | JSON: `{url, detected, technologies: [{name, version, categories}], error, source}` | fetched OK (technologies may be empty) | fetch failed / bad args (JSON carries `error`) |
| `userscripts/webstack` | qutebrowser env (`QUTE_URL`, `QUTE_FIFO`) | one `message-info webstack: ...` line into `$QUTE_FIFO`, or full JSON on stdout when `QUTE_FIFO` is unset | stack printed | detection error (JSON or `message-error` line) |
| `url-to-agent` | `QUTE_URL` or `$1` | one `message-info url-to-agent: ...` line (or stdout confirmation) | URL appended to the agent-bridge queue file | no URL given (`message-error` / JSON) |

`skillui` is a separate binary (npm-global) and not wrapped here; its outputs
are `tokens/colors.json`, `typography.json`, `DESIGN.md` in `--out`.

## Install (manual, non-repo paths)

```bash
ln -s $REPO/src/browser-analysis/userscripts/webstack \
      ~/.local/share/qutebrowser/userscripts/webstack
# one bind line in ~/.config/qutebrowser/config.py:
#   config.bind("wa", "spawn --userscript webstack")
```

## Limits

- Extension detection is a single HTTP fetch: no JS rendering, no crawling;
  signals come from headers, meta tags and DOM patterns. SPA-known stacks
  under heavy bundling may under-report.
- `wappalyzer-python3` is consumed as a library via `uv run --with
  'wappalyzer-python3==0.0.11'` because the package ships no console script.
- Never pass `update=True` to `Wappalyzer` — silently breaks script-based
  detection in this library generation.

## Agent bridge

`url-to-agent` hands the current URL to the next agent session. **This is the
documented FALLBACK contract, not a designed integration**: as of 2026-10-26
`~/.gentle-shell/agent/` has no idiomatic handoff mechanism (`agents/` = role
definitions, `chains/` = workflow chains, `extensions/` = usage tracking —
nothing consumes queued input). So the script appends one line per URL:

```
~/.gentle-shell/agent/queue/web-analysis.txt   #  <URL>\t<ISO-8601 UTC>
```

The **next OpenCode session starts by reading that file** (top line = oldest;
process entries FIFO; remove the line after acting on it). When gentle-shell
ships a designed handoff mechanism, migrate `url-to-agent` to it and delete
this fallback note.

Usage: from qutebrowser press `wA`, or standalone `url-to-agent <URL>`.
