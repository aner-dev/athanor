Status: Active
Lane: refine/miniflux-visual
Base: forgejo/main

## Specs

S1. "veo la UI de miniflux algo 'gris' y con poco syntax highlighting. podriamos mejorarla? hacerla mas 'azul celestino' y syntax highlighiting y atractiva?"
S2. "JS highlighter añade mucho peso? no quiero gastar resources innecesariaemtne? si NO añade casi nada, si, incluilo"

## Tasks

T1 [x] S1, S2 — Author a small sky-blue CSS theme and lightweight inline code tokenizer as versioned assets; no CDN, no heavy library, no external requests; route: parent inline; commit: this slice.
T2 [x] S1, S2 — Extend `apps/miniflux/config/user-settings.yaml` and its reconciler to declare/apply `stylesheet` and `custom_js` from repository files through `PUT /v1/users/{id}`; hermetic tests; route: parent inline; commit: this slice.
T3 [x] S1, S2 — Apply the assets live with a temporary API key to both declared users and verify API/UI-side state without printing credential values; route: parent inline; commit: this slice.
T4 [x] S1, S2 — Document the visual contract and resource cost, run local gates and open the PR; route: parent inline; commit: this slice.
T5 [ ] S1, S2 — CI, fresh review, merge, post-merge proof and lane cleanup; route: parent inline; commit: n/a.

## Log

L1 (user, verbatim): "veo la UI de miniflux algo 'gris' y con poco syntax highlighting. podriamos mejorarla? hacerla mas 'azul celestino' y syntax highlighiting y atractiva?"
L2 (user, verbatim): "JS highlighter añade mucho peso? no quiero gastar resources innecesariaemtne? si NO añade casi nada, si, incluilo"
L3 (decision): implement per-user Miniflux visual polish through supported API fields `stylesheet` and `custom_js`. Keep `dark_serif` as the base theme. Use a hand-written lightweight tokenizer, not highlight.js or any CDN. Target small CSS/JS assets and document their byte cost. CSS/JS are trusted code rendered with a CSP nonce in authenticated pages, so keep the JS deterministic and limited to `pre`/`code` nodes.
L4 (constraints): no global config exists in Miniflux 2.3.5 for theme/CSS/JS; no new instance, no new user, no UI-as-SSOT, no secret values in repo/output. The house visual identity is ember/parchment/umber/bronze/flame/gold; this lane is an explicit Miniflux-specific sky-blue exception requested by the operator, not a change to the house brand. design/system.md is stale against two CSS sources, so no stale token is treated as authoritative.

L5 (T1 evidence): added `apps/miniflux/assets/sky-blue.css` (2,584 bytes) and `apps/miniflux/assets/lightweight-highlighter.js` (2,171 bytes), 4,755 bytes total. The JS is DOM-safe (`createTextNode`/`textContent`, no `innerHTML`, `eval`, CDN or external URL), skips code blocks over 120k chars, and is guarded by `node --check`.

L6 (T2 evidence): user-settings registry now declares `stylesheet_path` and `custom_js_path`; reconciler reads those repo assets, compares SHA-256 hashes and sends full `theme`/`stylesheet`/`custom_js` on `PUT /v1/users/{id}`. Multi-line fields are base64-decoded from jq because `@tsv` escaped newlines and broke convergence; this was found and fixed in fixtures. Hermetic suite is 13/13 PASS; shellcheck, yq, node syntax and diff check PASS. README and RSS setup guide document the visual contract and byte cost.

L7 (T3 evidence, live): pre-check showed empty stylesheet/custom_js on both users (SHA-256 of empty string) while theme was already `dark_serif`; `--apply` updated both users (`APPLIED changes=2`); post-check printed `NO DRIFT`. Final `/v1/users` shape showed both users `theme=dark_serif`, `stylesheet_bytes=2583`, `custom_js_bytes=2170` (shell command substitution strips the trailing newline from each 2,584/2,171-byte repo file). Temporary admin API key was deleted.

L8 (pre-PR gates): branch was private (no upstream configured), so the advanced `forgejo/main` was integrated with a signed merge commit `8339b0148` instead of a rewrite. Local suites: user settings 13/13, feed reconcile 34/34, domain profiles 24/24, manga sources 9/9; yq, shellcheck, node syntax and diff check PASS. `check-base-integrity.sh --base forgejo/main --all` PASS with ancestry and tree-drift green; merge commit signature verified `G`.
