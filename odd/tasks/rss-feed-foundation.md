# ODD A — RSS feed foundation

Status: Active. Base forgejo/main 341b37806. Parent plan: `odd/rss-intelligence/a-feed-foundation.md`.
Risk: item 2 (Miniflux API credential handling in automation); no live mutation without explicit verification.

## Specs

S1. "ejecutá ODD A, con sub-agente de punta  apunta, y limpiá"
S2. "acuérdate que todo es config as code, eso es lo importante. And or through API. Así que prefiero darte mis preferencias humanas through high level language y que con ese prompt vos lo traduzcas en configuración mecánica de mini flocks."
S3. "Ahora mismo me gustaría que me crees una estructuración y segmentación entre diferentes tópicos que puedo inyectar en RSS. Es decir, además de política, ¿qué de más dominios debería incluir en RSS para informarme?"
S4. "Me gustaría ver noticias sobre economía y política global... Más que nada criptomonedas y los tópicos más relevantes."
S5. "Define `apps/miniflux/config/feeds.yaml` as the SSOT for categories and feeds."
S6. "Implement reconcile through Miniflux API: `POST /v1/categories`, `POST /v1/feeds`, `PUT /v1/feeds/{id}/refresh`, `GET /v1/export`; dedupe by URL; disabled not deleted."
S7. "Add fixture tests for new, renamed, removed and duplicate feeds; assert no history deletion and no secret material."

## Tasks

T1 [x] S1-S7 — Implement feed registry, reconcile script, OPML export helper, tests and Miniflux README update; route: gentle-ai-worker (end-to-end); commit: pending.
T2 [x] S1, S6 — Parent verification: static checks, script tests, secret scan and live read-only/apply proof; route: parent inline; commit: pending.
T3 [x] S1, S6 — Independent verification for high-risk item 2; route: gentle-ai-verify; commit: pending.
T4 [ ] S1 — Push, CI, fresh merge review and merge; route: parent inline; commit: pending.
T5 [ ] S1 — Clean owned merged worktrees with the `limpia` token; route: parent inline; commit: n/a.

## Log

L1 (user, verbatim): "ejecutá ODD A, con sub-agente de punta  apunta, y limpiá"

L2 (plan source): `odd/rss-intelligence/a-feed-foundation.md` is the normative annex. It defines the 11 categories, official seed sources, API reconcile behavior, OPML export and fixture tests.

L3 (authorization boundaries): the `limpia` token authorizes retiring worktrees/branches this session created and already merged. No other lane is touched. No live Miniflux mutation happens in this slice without separate proof and approval.

L4 (implementation and verification, 2026-11-23): worker created `apps/miniflux/config/feeds.yaml` (11 categories, 19 verified feeds after dropping BLS/State broken sources), `scripts/rss-feed-reconcile.sh`, `tests/scripts/test-rss-feed-reconcile.sh` and the README section. Parent corrected three real defects found during live apply: API key argv/xtrace leak (credential now travels only through curl config stdin), `POST /v1/feeds` returns `feed_id`, and Miniflux canonicalizes some feed URLs so exact-URL matching must fall back to exact title. `gentle-ai-verify` returned GO after the credential fix. Final local checks: 34/34 tests, shellcheck, yq, secret scan, diff check PASS. Live proof with a temporary API key: `--check` drift before apply, `--apply` converged, `--check` NO DRIFT, OPML export 41 lines. Temporary API keys were deleted after each run.
