Status: Active
Lane: refine/miniflux-user
Base: forgejo/main

## Specs

S1. "Settings Options en su UI Así que pone Dark Mode como default Y ejecutar un config As Code O D Workflow ya que acordate que todo tiene que ser Config as Code and or through API Codes"
S2. "También veo todo vacío MiniFlocks Así que ¿Cómo podemos empezar a llenarlo? Es decir, que falta para ya tener mi RSS setup óptimo y completo Recordás el approach político que te mencioné y demás sources?"
S3. "authelia canónico"

## Tasks

T1 [x] S1, S3 — Add a declarative Miniflux user-settings registry and API reconcile script for theme defaults; hermetic tests; route: parent inline; commit: this slice.
T2 [x] S2, S3 — One-time controlled bootstrap of an `authelia` API key/session and reconcile of the existing 22 feeds into that user; verify NO DRIFT without deleting `admin` data; route: parent inline; commit: this slice.
T3 [x] S1, S2, S3 — Apply `dark_serif` through the API to the canonical user and break-glass admin; prove current-user identity, feed count and unread counters; route: parent inline; commit: this slice.
T4 [x] S1-S3 — Document the remaining RSS setup gaps and political/source approach, run local gates and open the PR; route: parent inline; commit: this slice.
T5 [ ] S1-S3 — CI, fresh review, merge, post-merge proof and lane cleanup; route: parent inline; commit: n/a.

## Log

L1 (user, verbatim): "ok, sigamos con miniflux. Settings Options en su UI Así que pone Dark Mode como default Y ejecutar un config As Code O D Workflow ya que acordate que todo tiene que ser Config as Code and or through API Codes También veo todo vacío MiniFlocks Así que ¿Cómo podemos empezar a llenarlo? Es decir, que falta para ya tener mi RSS setup óptimo y completo Recordás el approach político que te mencioné y demás sources?"

L2 (decision): operator selected `authelia canónico`; `admin` remains break-glass only. No UI-as-SSOT, no new instance, no new user, no new ntfy topic, no secret value in output. Dark Mode is a per-user Miniflux setting (`PUT /v1/users/{userID}`, field `theme`), so it must be reconciled by API and declared in versioned config.

L3 (live read-only evidence, 2026-11-24): Miniflux has users `admin` id=1 theme=`light_serif`, and `authelia` id=2 theme=`dark_serif`. The 22 configured feeds all have `user_id=1`, `parsing_error_count=0`, and 1,834 unread entries are visible to the admin API key. Only `Anime / Manga` is hidden; `Politics / Diplomacy` and `Macro & Central Banks` are visible. The empty UI is therefore most plausibly the OIDC-created `authelia` user with zero feeds, not a feed-fetch failure or hidden-category policy.

L4 (scope guard): this lane does not delete the `admin` user, admin feeds, entries, themes in browser storage, or any historical data. Migration is additive and reversible through the existing versioned feed registry. Destructive consolidation requires a separate explicit decision.

L5 (T1 evidence): added `apps/miniflux/config/user-settings.yaml`, `scripts/miniflux-user-settings-reconcile.sh`, `tests/scripts/test-miniflux-user-settings.sh` and README section. The reconciler uses only the API and curl config-stream token handling. Hermetic suite: 12/12 PASS; shellcheck and diff check PASS.

L6 (T2 evidence, live): pod=miniflux-75777f48db-lpb5d; authelia precheck via Basic auth (read-only) API keys=0 feeds=0; temporary key POST /v1/api-keys HTTP 201 (description=temporary-authelia-migration); `--check` exit=1 drift_feeds=22 drift_categories=11; `--apply` exit=0 create_feeds=22 create_categories=11 update_feeds=0 update_categories=0 APPLIED changes=33; post-check exit=0 `NO DRIFT`; export=/tmp/miniflux-feeds-authelia.opml lines=44 xmlUrl_lines=22; temporary key DELETE /v1/api-keys/{id} HTTP 204; no admin user, feed or entry touched and no credential value recorded.

L7 (T3 evidence, live): user-settings pre-check showed admin id=1 `light_serif` drift and authelia id=2 already `dark_serif`; `--apply` updated only admin, printed `APPLIED changes=1`; post-check printed `NO DRIFT`; final `/v1/users` showed both users `dark_serif`. Temporary admin API key was deleted. Feed migration spot-check via `miniflux -export-user-feeds authelia` showed 22 `xmlUrl` entries.

L8 (T4 documentation): added `docs/guides/miniflux-rss-setup.md` with the identity/source baseline, the political domain-profile approach, the seven ordered gaps and the next source-coverage slice. Guide index and Miniflux workload README link to it. No new source URL was invented and no destructive identity consolidation was authorized.

L9 (pre-PR gates): branch was private (no upstream configured), so the advanced `forgejo/main` was integrated with a signed merge commit `aef78d95e` instead of a rewrite. `check-base-integrity.sh --base forgejo/main --all` PASS with ancestry and tree-drift green. Local suites: user settings 12/12, feed reconcile 34/34, domain profiles 24/24, manga sources 9/9; yq, shellcheck and diff check PASS. Merge commit signature verified `G`.

L10 (fresh review correction): fresh-session-equivalent diff review found one trailing-whitespace defect in this tracker's verbatim L1; it was collapsed to a single line before merge. All four hermetic suites and shellcheck were re-run green after the correction. CI is re-evaluating the final head.
