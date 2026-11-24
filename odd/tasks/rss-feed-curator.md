# RSS feed curator skill and manga sources

Status: Active. Base forgejo/main (new lane). Parent program: `odd/tasks/rss-intelligence-program.md`.
Risk: none. Read-only research plus versioned feed registry/docs; no secret or app-manifest changes.

## Specs

S1. "Crear skill + fuentes manga"
S2. "me gustaría estar al tanto de las últimas noticias de Berserk, el manga, y One Piece. Otro manga."
S3. "Tenemos el suficientemente óptimo harness para que yo con estas high level instructions de que noticias quiero ver, vos la traduzcas en un plan ODD de implementación mecánica para SRSS o aún no."
S4. "Tenemos a Gentic Skills de Mini Flux, y si no es así, creo que deberíamos tenerlas."

## Tasks

T1 [x] S1-S4 — Research verified feed sources for Berserk, One Piece and broader manga news; classify official/aggregator/bridge and reject unproven URLs; route: gentle-ai-explore; commit: this slice.
T2 [x] S1, S3, S4 — Create `.agents/skills/rss-feed-curator/SKILL.md` with LLM-first trigger, hard rules, decision table, reconcile workflow and output contract; route: gentle-ai-worker; commit: this slice.
T3 [x] S2 — Add verified manga feed entries to `apps/miniflux/config/feeds.yaml` and update Miniflux README/tests as needed; route: gentle-ai-worker; commit: this slice.
T4 [x] S1-S4 — Parent verification: feed parseability, registry tests, skill validation, live read-only `--check` then `--apply` with temporary API key; route: parent inline; commit: this slice.
T5 [ ] S1-S4 — CI, merge and post-merge proof; route: parent inline; commit: pending.
T6 [ ] S1 — Clean owned merged lane with `limpia` token; route: parent inline; commit: n/a.

## Log

L1 (user, verbatim): "Crear skill + fuentes manga"
L2 (prior human intent): "me gustaría estar al tanto de las últimas noticias de Berserk, el manga, y One Piece. Otro manga."
L3 (gap): current main has 11 categories and 19 feeds; `anime_manga` has only ANN and MAL general news. No RSS/Miniflux curator skill exists; only `native-oidc-consumer`, `ntfy` and `fetch-strategy` are related.
L4 (boundaries): no invented feed URLs, no paid services, no UI-as-SSOT, no secret values in repo or output. Human gate owns live application after dry-run evidence.

L5 (verification and blocker): five new manga sources returned HTTP 200 and XML roots in independent probes. Local gates passed: reconcile tests 34/34, domain-profile tests 24/24, manga-source tests 11/11, yq, shellcheck, skill structure, diff check. Live `--check/--apply` could not run: `mise run bao:auth -- --root` failed twice with DNS resolution for `bao.athanor.local` (`lookup ... on 9.9.9.9:53: no such host`). No alternative BAO route or credential was invented. The PR contains only versioned config/docs/skill; live feed application remains blocked until OpenBao route/DNS is available.

L6 (delivery blocker): branch `feat/rss-feed-curator` was pushed successfully over SSH with signed commit `91c1e3a2`, but PR creation via `gt:agent` could not read the Forgejo credential from `secret/data/host/agent/gt` after the OpenBao route disruption; `cluster:bao-session` mint was also refused. No PR number exists for this lane. Do not claim PR creation or live apply until OpenBao connectivity/credential read is restored.

L7 (retry and live correction, 2026-11-24): after the operator added temporary hosts entries, PR #863 was created and live apply was attempted. Miniflux rejected the first new feed with `fetcher: ... darkhorse.com ... Service Unavailable` through the gost fetcher, although direct XML fetch returned 200. Dark Horse entries were removed from the active registry and recorded as a research gap; MangaUpdates Berserk release RSS was added as an explicitly labelled community source. Live apply is retried with the corrected registry.

L8 (second live correction): the retry then failed on Hakusensha Berserk search RSS with the same `fetcher: ... Service Unavailable` through gost. Hakusensha was removed from the active registry and recorded beside Dark Horse as a research gap. Active sources are now ANN, MAL, MangaUpdates One Piece, MangaUpdates Berserk and Crunchyroll News. Live apply is retried again; no further source will be added without successful fetch evidence.

L9 (successful live apply, 2026-11-24): with only fetch-verified sources active, `--check` reported exactly three missing feeds, `--apply` created feeds 20-22 (`changes=3`), post-check printed `NO DRIFT`, and OPML export produced 44 lines. Temporary API key was deleted. Local gates: reconcile 34/34, domain profiles 24/24, manga sources 9/9, yq, shellcheck and diff check PASS.
