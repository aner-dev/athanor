Status: Active
Lane: refine/miniflux-user
Base: forgejo/main

## Specs

S1. "Settings Options en su UI Así que pone Dark Mode como default Y ejecutar un config As Code O D Workflow ya que acordate que todo tiene que ser Config as Code and or through API Codes"
S2. "También veo todo vacío MiniFlocks Así que ¿Cómo podemos empezar a llenarlo? Es decir, que falta para ya tener mi RSS setup óptimo y completo Recordás el approach político que te mencioné y demás sources?"
S3. "authelia canónico"

## Tasks

T1 [x] S1, S3 — Add a declarative Miniflux user-settings registry and API reconcile script for theme defaults; hermetic tests; route: parent inline; commit: this slice.
T2 [ ] S2, S3 — One-time controlled bootstrap of an `authelia` API key/session and reconcile of the existing 22 feeds into that user; verify NO DRIFT without deleting `admin` data; route: parent inline; commit: pending.
T3 [ ] S1, S2, S3 — Apply `dark_serif` through the API to the canonical user and break-glass admin; prove current-user identity, feed count and unread counters; route: parent inline; commit: pending.
T4 [ ] S1-S3 — Document the remaining RSS setup gaps and political/source approach, run gates, PR, post-merge proof and lane cleanup; route: parent inline; commit: pending.

## Log

L1 (user, verbatim): "ok, sigamos con miniflux. 
Settings Options en su UI Así que pone Dark Mode como default Y ejecutar un config As Code O D Workflow ya que acordate que todo tiene que ser Config as Code and or through API Codes También veo todo vacío MiniFlocks Así que ¿Cómo podemos empezar a llenarlo? Es decir, que falta para ya tener mi RSS setup óptimo y completo Recordás el approach político que te mencioné y demás sources?"

L2 (decision): operator selected `authelia canónico`; `admin` remains break-glass only. No UI-as-SSOT, no new instance, no new user, no new ntfy topic, no secret value in output. Dark Mode is a per-user Miniflux setting (`PUT /v1/users/{userID}`, field `theme`), so it must be reconciled by API and declared in versioned config.

L3 (live read-only evidence, 2026-11-24): Miniflux has users `admin` id=1 theme=`light_serif`, and `authelia` id=2 theme=`dark_serif`. The 22 configured feeds all have `user_id=1`, `parsing_error_count=0`, and 1,834 unread entries are visible to the admin API key. Only `Anime / Manga` is hidden; `Politics / Diplomacy` and `Macro & Central Banks` are visible. The empty UI is therefore most plausibly the OIDC-created `authelia` user with zero feeds, not a feed-fetch failure or hidden-category policy.

L4 (scope guard): this lane does not delete the `admin` user, admin feeds, entries, themes in browser storage, or any historical data. Migration is additive and reversible through the existing versioned feed registry. Destructive consolidation requires a separate explicit decision.

L5 (T1 evidence): added `apps/miniflux/config/user-settings.yaml`, `scripts/miniflux-user-settings-reconcile.sh`, `tests/scripts/test-miniflux-user-settings.sh` and README section. The reconciler uses only the API and curl config-stream token handling. Hermetic suite: 12/12 PASS; shellcheck and diff check PASS.
