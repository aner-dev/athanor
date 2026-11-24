Status: Active
Lane: refine/miniflux-title-palette
Base: forgejo/main

## Specs

S1. "categories sigue todo en celeste, solo veo algunos iconos con colores diferentes, pero necersito algo mas de color variation."
S2. "quiza en los titulos?"
S3. "anda probando difertetnes paletas"

## Tasks

T1 [x] S1-S3 — Inspect live Miniflux DOM for category/title selectors and implement restrained title/entry color variation plus switchable palette experiments; keep assets DOM-safe and small; route: parent inline; commit: this slice.
T2 [x] S1-S3 — Update hermetic tests/docs and apply live with a temporary API key; verify drift and byte cost; route: parent inline; commit: this slice.
T3 [ ] S1-S3 — Gates, PR and parent-managed merge/cleanup when authorized; route: parent inline; commit: pending.

## Log

L1 (user, verbatim): "categories sigue todo en celeste, solo veo algunos iconos con colores diferentes, pero necersito algo mas de color variation. quiza en los titulos? anda probando difertetnes paletas"
L2 (design guard): this is a visual iteration on the already-merged category language. No stored category rename, no feed duplication, no new user, no CDN/external request, no `innerHTML`/`eval`, no workload change. Palette experiments must be selectable without editing Miniflux settings.
L3 (workspace note): design/system.md is stale against two CSS sources; no stale token is treated as authoritative here. This lane owns only Miniflux visual assets, its user-settings test and a short visual guide update.

L4 (evidence): Miniflux v2.3.5 templates confirm `.entry-item > header .item-title` and `span.category` for unread entries, and `.category-item .item-title` for the Categories page. JS now sets `data-sky-category` on the entry/category-item scope and CSS colors `.item-title a`; palettes switch by `?sky=signal|vintage|neon` via `html[data-sky-palette]`. Assets: CSS 5,306 B + JS 5,615 B = 10,921 B; hermetic suite 18/18 PASS; node and shellcheck PASS. Live apply updated both users (`APPLIED changes=2`, `NO DRIFT`, live CSS 5,305 B / JS 5,599 B, temp key deleted).
