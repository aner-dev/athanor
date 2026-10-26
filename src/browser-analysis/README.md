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

`url-to-agent` (hands the current URL to a home-agent session) lands with T4 of
this feature — not present in this slice.
