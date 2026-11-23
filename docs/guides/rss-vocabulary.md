# RSS vocabulary and feed topology

This is the homelab-facing reference for RSS terms and their operational meaning. The longer curated note lives in the operator's PKM at `/home/aner/pkm/200 - memoria/SILO - programming/rss vocabulario.md`; do not duplicate that note here.

## The three layers

| Layer | What it is | Homelab example |
| --- | --- | --- |
| Format | RSS 2.0 or Atom 1.0 XML published by a source | Federal Reserve press releases, GitHub `releases.atom` |
| Aggregator | Software that polls feeds, stores entries and presents a queue | Miniflux, backed by CNPG |
| Portability | File that lists subscriptions and folders | OPML |

RSS is not a hosted service and does not require a paid account. Inoreader/Feedly are third-party readers; Miniflux is ours.

## Terms

- **feed / subscription** — XML document with recent entries.
- **entry / item** — one dated unit: title, link, id/guid, summary or content.
- **polling** — the reader asks "is there anything new?" on an interval.
- **refresh** — a forced poll via UI or `PUT /v1/feeds/{id}/refresh`.
- **OPML** — XML outline of feed URLs and categories; used for import/export, not content.
- **category** — visual grouping inside the reader; not a filter by itself.
- **unread / starred** — queue state and manual preservation, respectively.
- **guid / id** — stable identity that prevents duplicate entries across polls.
- **enclosure** — attached media, used by podcast feeds.
- **crawler / full text** — fetch the original page and replace the summary with full content. Higher signal, higher network cost and failure surface.
- **bridge / generator** — synthetic feed where no official one exists (RSSHub, Piped, Invidious, custom poller). It is a dependency, not a guarantee.

## Feed discovery

Check `/feed`, `/feed.xml`, `/rss`, `/rss.xml`, `/atom.xml`, `/releases.atom`, or the page's `<link rel="alternate" type="application/rss+xml">`.

```sh
curl -sL https://example.org | rg -i 'alternate|rss|atom'
```

Do not invent a path when a site has no feed. Choose an official feed, a deliberate bridge, or no feed.

## OPML shape

```xml
<opml version="2.0">
  <head><title>Mis suscripciones</title></head>
  <body>
    <outline text="Economia">
      <outline type="rss"
        text="Federal Reserve"
        xmlUrl="https://www.federalreserve.gov/feeds/press_monetary.xml"
        htmlUrl="https://www.federalreserve.gov" />
    </outline>
  </body>
</opml>
```

`xmlUrl` is the load-bearing field; `htmlUrl` is the human site.

## YouTube caveat

YouTube channel Atom feeds of the form `https://www.youtube.com/feeds/videos.xml?channel_id=<UC...>` currently work but are de facto and undocumented: recent entries only, possible transient failures, no private/members-only content. RSS is not "injected into YouTube"; it is a separate document the reader polls. Alternatives are RSSHub, Piped/Invidious, or an official Data API poller — each adds its own dependency and quota/rate-limit surface.

## Miniflux API surface

From [the official API reference](https://miniflux.app/docs/api.html):

- Create feed: `POST /v1/feeds` with JSON `{"feed_url":"...","category_id":22}`.
- Create category: `POST /v1/categories` with `{"title":"..."}`.
- Import OPML: `POST /v1/import` with the raw XML body.
- Export OPML: `GET /v1/export`.
- Refresh: `PUT /v1/feeds/{id}/refresh` or `PUT /v1/feeds/refresh`.
- Full text: `crawler: true` on feed creation or `GET /v1/entries/{id}/fetch-content`.

Preferred auth for automation is an API key via `X-Auth-Token`; Basic auth works for break-glass checks.

## Config-as-code boundary

The Miniflux UI is for reading, starring and history review. The **feed list is configuration**: keep the desired state in a versioned file and reconcile it through the API. Otherwise the repo and the UI drift, and nobody can answer "who owns feed number 12?".

Miniflux has categories, per-user data and `hide_globally`, but no native host-bound profiles/views or WebSocket feed push. True domain-separated interfaces need either separate instances/users or an upstream feature binding hostnames to per-domain profiles. Outbound webhooks and ntfy integrations exist for notifications.

## References

- [Miniflux API](https://miniflux.app/docs/api.html)
- [Miniflux webhooks](https://miniflux.app/docs/webhooks.html)
- RSS reader selection: `docs/research/rss-reader-selection.md` in the Miniflux implementation worktree (decision rationale; not yet on main).
- [Miniflux OIDC TIL](../til/2026-11-23-miniflux-oidc-proxy-and-cnp-dnat.md)
