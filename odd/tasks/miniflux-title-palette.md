Status: Active
Lane: refine/miniflux-title-palette
Base: forgejo/main

## Specs

S1. "categories sigue todo en celeste, solo veo algunos iconos con colores diferentes, pero necersito algo mas de color variation."
S2. "quiza en los titulos?"
S3. "anda probando difertetnes paletas"

## Tasks

T1 [ ] S1-S3 — Inspect live Miniflux DOM for category/title selectors and implement restrained title/entry color variation plus switchable palette experiments; keep assets DOM-safe and small; route: parent inline; commit: pending.
T2 [ ] S1-S3 — Update hermetic tests/docs and apply live with a temporary API key; verify drift and byte cost; route: parent inline; commit: pending.
T3 [ ] S1-S3 — Gates, PR and parent-managed merge/cleanup when authorized; route: parent inline; commit: pending.

## Log

L1 (user, verbatim): "categories sigue todo en celeste, solo veo algunos iconos con colores diferentes, pero necersito algo mas de color variation. quiza en los titulos? anda probando difertetnes paletas"
L2 (design guard): this is a visual iteration on the already-merged category language. No stored category rename, no feed duplication, no new user, no CDN/external request, no `innerHTML`/`eval`, no workload change. Palette experiments must be selectable without editing Miniflux settings.
L3 (workspace note): design/system.md is stale against two CSS sources; no stale token is treated as authoritative here. This lane owns only Miniflux visual assets, its user-settings test and a short visual guide update.
