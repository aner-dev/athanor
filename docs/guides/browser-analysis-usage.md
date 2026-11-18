# Browser Analysis — Usage Guide

> **One-command site stack detection + design token extraction** from qutebrowser, zen-browser, or CLI.
> Replicates the aesthetics of reference sites (e.g., `openwallet.sh`) in your portfolio.

---

## Quick Reference

| Tool | Bind / Command | What it does |
|------|----------------|--------------|
| **qutebrowser** | `wa` | Shows technology stack as a qutebrowser message |
| **qutebrowser** | `wA` | Queues current URL to agent bridge (`~/.gentle-shell/agent/queue/web-analysis.txt`) |
| **CLI** | `src/browser-analysis/detect-stack <URL>` | JSON stack report (single fetch) |
| **CLI** | `skillui --url <URL> --out <DIR>` | Design tokens → `DESIGN.md`, `SKILL.md`, fonts, screenshots |
| **CLI** | `src/browser-analysis/url-to-agent <URL>` | Manual queue to agent bridge |

---

## Prerequisites (one-time)

```bash
# Stack detection backend (library, no CLI entrypoint)
uv tool install wappalyzer-python3@0.0.11  # fails by design; use uv run --with instead

# Design tokens
npm i -g skillui  # npm prefix ~/.local per ~/.npmrc (already set)
```

Verify:
```bash
uv run --with 'wappalyzer-python3==0.0.11' --no-project python -c "from Wappalyzer import Wappalyzer; print('OK')"
skillui --help
```

---

## qutebrowser Setup

### 1. Install userscripts

```bash
REPO="$HOME/workspaces/homelab"  # adjust to your clone path

ln -sf "$REPO/src/browser-analysis/userscripts/webstack" \
       ~/.local/share/qutebrowser/userscripts/webstack

ln -sf "$REPO/src/browser-analysis/userscripts/url-to-agent" \
       ~/.local/share/qutebrowser/userscripts/url-to-agent
```

### 2. Add binds to `~/.config/qutebrowser/config.py`

```python
# Stack detection (wa)
config.bind("wa", "spawn --userscript webstack")

# Agent bridge (wA) — queues URL for next OpenCode session
config.bind("wA", "spawn --userscript url-to-agent")
```

### 3. Reload qutebrowser config

`:config-source` in qutebrowser, or restart.

### 4. Test

- Open any site (e.g., `https://openwallet.sh`)
- Press `wa` → message: `webstack: Cloudflare, Vercel`
- Press `wA` → message: `url-to-agent: queued https://openwallet.sh -> web-analysis.txt`

### 5. Consume queued URLs in next agent session

```bash
# The queue file (FIFO, tab-separated: URL + ISO-8601 UTC)
cat ~/.gentle-shell/agent/queue/web-analysis.txt

# Example output:
# https://openwallet.sh	2026-10-26T15:00:38Z
# https://example.com	2026-10-26T15:01:12Z

# Next OpenCode session reads this file, processes top line first,
# removes the line after acting on it.
```

---

## zen-browser Setup

zen-browser has no native userscript API like qutebrowser. Use **extensions** as the primary path, CLI as fallback.

### Option A: Extensions (recommended)

| Extension | What it gives | Notes |
|-----------|---------------|-------|
| **Wappalyzer** | Tech stack badge in toolbar | Works in zen; enable in `about:addons` |
| **DevScope** | Deeper inspection (CSS, fonts, animations) | More detail than Wappalyzer |

**Compact Mode install bug workaround** (zen-specific):

1. Open `about:preferences` → **General** → **Compact Mode** → **OFF**
2. Install extension
3. Re-enable Compact Mode if desired

If install still fails: `about:config` → `extensions.allowInsecureAddons` → `true` (temporarily).

### Option B: CLI fallback (works from any terminal)

```bash
# Stack detection
src/browser-analysis/detect-stack https://openwallet.sh

# Design tokens (output to portfolio research dir)
skillui --url https://openwallet.sh --out ~/workspaces/portfolio/research/openwallet

# Agent bridge (manual)
src/browser-analysis/url-to-agent https://openwallet.sh
```

### Option C: External "Send to CLI" via zen-browser shortcuts

Create a shell wrapper and bind to a zen-browser custom shortcut (requires `zen-browser` CLI or `flatpak`):

```bash
#!/usr/bin/env bash
# ~/bin/zen-to-analysis
URL="$1"
src/browser-analysis/detect-stack "$URL"
skillui --url "$URL" --out "/tmp/opencode/$(date +%s)"
src/browser-analysis/url-to-agent "$URL"
```

Then configure zen-browser to run `zen-to-analysis %u` on a keyboard shortcut (via OS-level hotkey daemon like `sxhkd` or `kmonad`).

---

## skillui — Design Token Extraction

```bash
# Basic (default mode: HTTP+CSS static, no JS rendering)
skillui --url https://openwallet.sh --out ~/workspaces/portfolio/research/openwallet

# Output structure:
# ~/workspaces/portfolio/research/openwallet/
# ├── DESIGN.md           # Human-readable token summary (colors, typography, spacing)
# ├── SKILL.md            # Machine-readable skill package for agents
# ├── fonts/              # Downloaded font files (Inter, JetBrains Mono, etc.)
# ├── screenshots/        # Homepage screenshot
# ├── references/         # Raw CSS references
# └── openwallet-design.skill/  # Portable skill package

# Heavy mode (requires Playwright — NOT pre-authorized, separate install)
# skillui --url https://openwallet.sh --out /tmp/x --mode ultra
```

### What you get (from `openwallet.sh` example)

| Category | Tokens |
|----------|--------|
| **Colors** | bg `#2b2b2b`, cards `#000`, muted `#6a6a6a`, accent cyan `#00b8db`/`#0092b8`, success mint `#00d492`/`#009966`, danger `#fb2c36` |
| **Typography** | Inter headings 56/49/48px w700, Inter 15px body, JetBrains Mono 14px code |
| **Spacing** | CSS variables in `DESIGN.md` (e.g., `--space-4: 1rem`, `--space-8: 2rem`) |
| **Animations** | Listed in `DESIGN.md` (scroll-driven, transitions) |

> **Note**: skillui 1.3.4 emits `DESIGN.md` + `SKILL.md` + fonts, **not** separate `upstream:tokens/colors.json` / `typography.json`. All token data is inside `DESIGN.md`.

---

## End-to-End Workflow: `openwallet.sh` → Portfolio

### From qutebrowser (fastest)

1. Navigate to `https://openwallet.sh`
2. `wa` → see stack: `Vercel, Cloudflare`
3. `wA` → queues URL for agent
4. Next OpenCode session:
   ```bash
   # Read queue
   cat ~/.gentle-shell/agent/queue/web-analysis.txt
   # Run skillui for design tokens
   skillui --url https://openwallet.sh --out ~/workspaces/portfolio/research/openwallet
   # Use DESIGN.md + SKILL.md to replicate in your portfolio
   ```

### From zen-browser (extension path)

1. Open `https://openwallet.sh` in zen
2. Click Wappalyzer badge → see stack
3. Click DevScope → inspect colors/fonts
4. Copy values manually, or run CLI for full export:
   ```bash
   skillui --url https://openwallet.sh --out ~/workspaces/portfolio/research/openwallet
   ```

### From CLI (scriptable, CI-friendly)

```bash
#!/usr/bin/env bash
# analyze-site.sh — batch analyze multiple reference sites
set -euo pipefail

SITES=(
    "https://openwallet.sh"
    "https://vercel.com"
    "https://github.com"
)

OUT_BASE="$HOME/workspaces/portfolio/research"

for url in "${SITES[@]}"; do
    name="$(echo "$url" | sed 's|https://||; s|/.*||')"
    out_dir="$OUT_BASE/$name"
    
    echo "=== $url ==="
    src/browser-analysis/detect-stack "$url" | jq .
    skillui --url "$url" --out "$out_dir"
    src/browser-analysis/url-to-agent "$url"
done
```

---

## Troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| `wa` does nothing | Userscript not executable or wrong path | `chmod +x ~/.local/share/qutebrowser/userscripts/webstack`; verify symlink target exists |
| `wa` shows `message-error` | Network / fetch failed | Check internet; try `detect-stack <URL>` manually |
| `skillui` fails with `ENOENT` | `--out` parent dir doesn't exist | Create parent: `mkdir -p ~/workspaces/portfolio/research` |
| zen-browser extension won't install | Compact Mode bug | Disable Compact Mode → install → re-enable |
| `wappalyzer-python3` import warns `SyntaxWarning` | Upstream library noise | Harmless; ignore |
| Agent bridge queue not consumed | No OpenCode session read it | Next session must read `~/.gentle-shell/agent/queue/web-analysis.txt` |

---

## Limits & Caveats

- **Stack detection**: Single HTTP fetch only — no JS rendering, no crawling. SPA-heavy sites may under-report.
- **skillui default mode**: Static HTTP+CSS — no scroll-driven animations, no dynamic fonts. Use `--mode ultra` (Playwright) for full fidelity (requires separate authorization + install).
- **Agent bridge**: Fallback contract only. No idiomatic handoff exists in `~/.gentle-shell/agent/` as of 2026-10-26. When one ships, `url-to-agent` will migrate.
- **No secrets**: Scripts never print env/credentials. `skillui` writes only to `--out` dir.

---

## File Locations Summary

| Path | Purpose |
|------|---------|
| `src/browser-analysis/detect-stack` | Bash shim → `uv run --with wappalyzer-python3==0.0.11` |
| `src/browser-analysis/detect_stack.py` | Python implementation (stable JSON output) |
| `src/browser-analysis/userscripts/webstack` | qutebrowser userscript (`wa`) |
| `src/browser-analysis/userscripts/url-to-agent` | qutebrowser userscript (`wA`) |
| `src/browser-analysis/url-to-agent` | Standalone CLI for agent bridge |
| `src/browser-analysis/README.md` | Technical contract reference |
| `src/browser-analysis/AGENTS.md` | Lane declaration (non-shipping, ADR-074 N/A) |
| `~/.gentle-shell/agent/queue/web-analysis.txt` | Agent bridge queue (FIFO, tab-separated) |

---

## Related

- Feature tracker: `odd/tasks/web-analysis-tooling.md` (T1–T6 evidence, route deviations)
- PR: #146 (merged to `forgejo/main`)
- ADR-074: First-party app code lane governance (this directory is explicitly non-shipping)