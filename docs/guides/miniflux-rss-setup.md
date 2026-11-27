# Miniflux RSS setup: current state and next gaps

This guide answers two questions without opening the Miniflux UI as a source of
truth: **what is already configured**, and **what is missing before the RSS
setup is complete**. The UI is for reading, starring and history review. The SSOT
is `apps/miniflux/config/feeds.yaml` for categories/feeds and
`apps/miniflux/config/user-settings.yaml` for per-user theme settings; both are
applied through the Miniflux API.

## Related guides

Use this guide as the hub, then follow the specialised path:

- [Miniflux reading workflow](miniflux-reading-workflow.md) — unread backfill,
  local rate measurement, one-click categories and the daily triage budget.
- [Miniflux visual language](miniflux-visual-language.md) — category accents,
  palette experiments, title coloring and the feed-image boundary.
- [RSS alternatives](../research/rss-alternatives.md) — why Miniflux remains
  the server and when Capy Reader/FreshRSS/RSSGuard should be reconsidered.
- [Post-Headscale VPN setup](post-headscale-vpn-setup.md) — how to compose
  Headscale, DNS, routing and TLS before promising phone access.
- [Config-as-code apply proof](../conventions/config-as-code-apply-proof.md) —
  why a merged PR is not yet applied live state.

## Identity and display baseline

- One Miniflux instance, one canonical daily user: `authelia` (id 2).
- `admin` (id 1) remains a break-glass/local account. Its duplicate feeds and
  historical entries are deliberately untouched; removing them is a destructive
  consolidation and needs an explicit decision.
- Both users use `dark_serif`. This is declared in `user-settings.yaml` and
  reconciled with `scripts/miniflux-user-settings-reconcile.sh`.
- `Anime / Manga` is the only `hide_globally: true` category. It is reached by
  deliberate category navigation, not by multiple users or instances (ADR-141).

## Visual contract

`apps/miniflux/assets/sky-blue.css` recolours the reader toward a dark
sky-blue palette while keeping the six built-in Miniflux theme IDs unchanged.
`apps/miniflux/assets/lightweight-highlighter.js` tokenises only `pre`/`code`
blocks in the authenticated reader page. Together they are 4,755 bytes, with no
CDN, external request, `innerHTML` or `eval`. The highlighter is a DOM-safe
hand-written tokenizer, not highlight.js; it skips code blocks over 120 KB to
avoid pathological CPU cost. Both assets are declared in
`apps/miniflux/config/user-settings.yaml` and reconciled by SHA-256 through
`PUT /v1/users/{userID}`.

This is an explicit Miniflux-specific exception to the house ember/parchment
visual identity. It does not change the organisation brand or any other app.

## Source baseline

The registry has 11 categories and 22 feeds. The active distribution is:

| Category | Feeds | Default view |
| -------- | -----: | ------------ |
| Macro & Central Banks | 7 | visible |
| Anime / Manga | 5 | hidden globally |
| Politics / Diplomacy | 4 | visible |
| Crypto / Digital Assets | 3 | visible |
| Breaking Events, Policy / Regulation / Law, Security Advisories | 1 each | visible |
| Markets / Financial Stability, Tech / AI / Cyber, Energy / Climate / Commodities, Society / Demographics / Health | 0 | visible but empty |

The political/source approach is deliberately domain-based, not identity-based.
`Politics / Diplomacy` is visible by default with Council on Foreign Relations,
Peterson Institute (PIIE), TOP DE IMPACTO, Café Kyoto and Kremlin events (EN).
`Macro & Central Banks` is visible with Federal Reserve press/speeches/SLOOS,
BIS, ECB, BEA, Eurostat and SEC. Community or interpretive sources are marked
`source_class: commentary`; official/institutional sources are `primary`.

## What is already complete

- Feed and category reconciliation is versioned, hermetic-tested and live-verified.
- `authelia` owns the same 22 feeds and 11 categories as the registry.
- Dark mode is API-applied and declared as code, not clicked into the UI.
- OPML export works as a backup artifact, not as the SSOT.
- The reader has a versioned sky-blue skin and lightweight syntax highlighting.
- Miniflux fetch health was clean at cut time: 0 parsing errors on admin feeds.
- RSS vocabulary, domain taxonomy and ADR-141 define the operating model.

## Open gaps, ordered by value

1. **Empty categories.** Four visible domains still have no feeds: Markets /
   Financial Stability, Tech / AI / Cyber, Energy / Climate / Commodities and
   Society / Demographics / Health. Add primary institutional feeds first, one
   research batch per category. No URL enters the registry until it returns
   parseable XML and Miniflux's gost fetcher can retrieve it; Dark Horse and
   Hakusensha are recorded research gaps exactly for failing that second test.
2. **Security advisory coverage.** Only Arch Linux Security Advisories is
   active. The host inventory and deterministic triage script exist, but the
   Annex B automation (pacman inventory, normalization, human-gated draft,
   existing ntfy topics) remains unimplemented. No new topic or standing agent
   publisher is authorized.
3. **Reading workflow.** There is no defined starred → PKM → action pipeline,
   no per-domain dedupe/rewrite rules and no review cadence. These are user
   workflow decisions, not feed registry syntax.
4. **Feed-health visibility.** `METRICS_COLLECTOR` is enabled but there is no
   dashboard or baseline for polling latency, parse errors or stale feeds.
   Absence of a panel is not evidence of health.
5. **Backup and restore.** OPML export is manual and ad hoc; there is no
   scheduled copy or restore drill. A full DB backup decision is separate from
   the feed registry.
6. **Retention.** Miniflux defaults already bound growth (60d read / 180d
   unread, bookmarks survive). Do not add periodic wipes without a backup and
   an explicit decision.
7. **Identity consolidation.** `admin` still owns duplicate feeds and entries.
   Leaving them is reversible; deleting them is destructive and out of scope
   until the operator explicitly orders consolidation.

## Recommended next slice

Open a new research lane for source coverage, not a UI session. For each empty
category, propose two to three primary sources with exact URLs and a stated
class (`primary` or `commentary`), verify direct XML and Miniflux/gost fetch,
then add only the survivors through a separate ODD slice. Keep the political
baseline visible; do not create per-domain users, instances or ntfy topics.

## Operational commands

```sh
MINIFLUX_API_KEY=... scripts/rss-feed-reconcile.sh --check
MINIFLUX_API_KEY=... scripts/rss-feed-reconcile.sh --apply
MINIFLUX_API_KEY=... scripts/rss-feed-reconcile.sh --export /tmp/miniflux-feeds.opml
MINIFLUX_API_KEY=... scripts/miniflux-user-settings-reconcile.sh --check
MINIFLUX_API_KEY=... scripts/miniflux-user-settings-reconcile.sh --apply
```

The key is temporary, created for the operation and deleted afterwards. Never
put its value in argv, a file in the repo or command output.
