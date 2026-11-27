---
name: rss-feed-curator
description: "Trigger: high-level reading intent, RSS feed research, Miniflux feed registry, manga/news sources, OPML export. Turn human intent into verified, versioned Miniflux feed registry entries."
license: Apache-2.0
metadata:
  author: athanor-homelab
  version: "0.1.0"
  status: experimental
  tags: "rss,miniflux,feeds,curator,manga,opml"
---

# RSS Feed Curator

## Activation Contract

Use when the human names what they want to follow (e.g. "Berserk, One Piece, más manga") and expects a Miniflux plan, not manual URL hunting. Output is candidate YAML for the feed registry plus evidence; live subscription changes follow only after approval. Adjacent display, user-settings and unread-volume requests hand off to the guides and reconciler named below; they never become guessed feed edits.

## Hard Rules

- Never invent a feed URL. Verify the feed parses and prove provenance from the publisher or catalog.
- Prefer official/publisher feeds; label aggregator, community, or bridge sources honestly with `source_class`.
- The UI is a reader, not SSOT: `apps/miniflux/config/feeds.yaml` is authoritative.
- Never duplicate an existing URL; identity is the URL.
- Keep `enabled: false` for deliberate deactivation; never delete history.
- Run `scripts/rss-feed-reconcile.sh --check` before any `--apply`.
- Live `--apply` requires an explicit human gate and temporary credentials only; export `MINIFLUX_API_KEY` in-process.
- No secret values in files, output, or reports.
- Treat the feed registry, user-settings registry, visual assets and unread report as separate SSOT surfaces. Do not solve a display or backlog request by inventing or duplicating feeds.
- A config-as-code merge is not a live apply proof. After any API-backed merge, run the relevant `--check → --apply → --check` flow from the canonical base and record `NO DRIFT`.

## Decision Gates

| Finding | Decision |
|---|---|
| Official/publisher feed found | Add as `source_class: primary`. |
| Only aggregator/community/bridge feed | Add as `source_class: commentary` with caveat. |
| Page-watch/no parseable RSS | Do not invent; record research gap. |
| URL already in registry | No duplicate; update only if asked. |
| Theme, stylesheet, custom JS or palette request | Route to `apps/miniflux/config/user-settings.yaml`, `scripts/miniflux-user-settings-reconcile.sh` and `docs/guides/miniflux-visual-language.md`; do not edit `feeds.yaml`. |
| Unread volume, category visibility or reading-time request | Use `scripts/miniflux-unread-report.sh` and `docs/guides/miniflux-reading-workflow.md`; do not bulk mark read or delete entries. |

## Execution Steps

1. Read `apps/miniflux/config/feeds.yaml` and `docs/research/rss-domain-taxonomy.md`; note domains/categories and the vocabulary guide.
2. Parse intent into domains and entities ("manga" → `anime_manga`; Berserk, One Piece).
3. Research feeds: publisher catalogs, page `<link rel="alternate">`, parseability, recent entries; log evidence URLs.
4. Draft YAML entries with `url`, `title`, `category`, `source_class`, `enabled`, `crawler`.
5. Run `tests/scripts/test-rss-feed-reconcile.sh`, `tests/scripts/test-miniflux-domain-profiles.sh`, then `scripts/rss-feed-reconcile.sh --check`; report results.
6. Present the registry diff and STOP for human approval. Apply only after approval, then `scripts/rss-feed-reconcile.sh --export PATH` for OPML.
7. After merge of any API-backed config change, prove live state with `docs/conventions/config-as-code-apply-proof.md`; do not let green CI stand in for applied state.

## Output Contract

Return candidate entries with `source_class`, evidence URL (feed + provenance page), category, risks/caveats, and exact commands with exit codes/results. For adjacent surfaces, name the correct SSOT file/tool and the live apply proof required. State research gaps instead of guessed URLs.

## References

- `docs/guides/rss-vocabulary.md`
- `docs/research/rss-domain-taxonomy.md`
- `apps/miniflux/config/feeds.yaml`
- `scripts/rss-feed-reconcile.sh`
- `apps/miniflux/config/user-settings.yaml`
- `scripts/miniflux-user-settings-reconcile.sh`
- `scripts/miniflux-unread-report.sh`
- `docs/guides/miniflux-reading-workflow.md`
- `docs/guides/miniflux-visual-language.md`
- `docs/conventions/config-as-code-apply-proof.md`
