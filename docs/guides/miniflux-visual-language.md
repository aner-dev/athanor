# Miniflux visual language

This guide records the reader-side visual language and the feed-image boundary.
`apps/miniflux/config/feeds.yaml` stays the SSOT for categories/feeds and
`apps/miniflux/config/user-settings.yaml` for per-user theme settings; neither
is changed by the visual language.

## Category language

The base is still the neutral sky-blue surface. Five functional accents add a
small, deliberately non-rainbow contrast set; every other category keeps the
default accent.

| Visible category text | DOM key | Accent | Emoji | CSS variable |
| --------------------- | ------- | ------ | ----- | ------------ |
| Security Advisories | `security` | red | 🛡 | `--sky-cat-security` |
| Politics / Diplomacy | `politics` | violet | 🏛 | `--sky-cat-politics` |
| Macro & Central Banks, markets/financial text | `macro` | amber | 📈 | `--sky-cat-macro` |
| Tech / AI / Cyber | `tech` | cyan-teal | 💻 | `--sky-cat-tech` |
| Anime / Manga | `anime` | pink | 🌸 | `--sky-cat-anime` |

The mapping is entirely client-side. Miniflux 2.3.5 renders category labels in
`span.category` elements ([unread list](https://github.com/miniflux/v2/blob/2.3.5/internal/template/templates/views/unread_entries.html#L64-L68),
[entry page](https://github.com/miniflux/v2/blob/2.3.5/internal/template/templates/views/entry.html#L162-L164)).
`lightweight-highlighter.js` reads the visible text of those spans and sets
`data-sky-category` plus an emoji `<span>` with `aria-hidden="true"`. The
category title in the DOM link, the Miniflux API and the YAML registry are never
renamed; screen readers still announce the original text. An unmatched label
gets no decoration and no `data-sky-category`.

Measured WCAG contrast against the two reader surfaces:

| Accent | on `--sky-surface` | on `--sky-surface-2` |
| ------ | ------------------: | --------------------: |
| security | 7.64:1 | 6.41:1 |
| politics | 9.14:1 | 7.67:1 |
| macro | 11.23:1 | 9.41:1 |
| tech | 10.51:1 | 8.81:1 |
| anime | 8.48:1 | 7.11:1 |

No transition or animation was added; the existing
`@media (prefers-reduced-motion: reduce)` block remains in force.

## Title coloring and palette experiments

Category accents now reach the entry title as well as the category badge. The
JS sets `data-sky-category` on the enclosing `.entry-item`, and on
`.category-item` in the Categories page, using the same visible-text mapping.
CSS then colors `.item-title a` and adds a thin left rule; Miniflux names,
API values and YAML categories remain unchanged.

Three restrained palettes are available without editing user settings:

| URL suffix | Palette | Character |
| ---------- | ------- | --------- |
| none or `?sky=signal` | signal | brighter, high-contrast accents; default |
| `?sky=vintage` | vintage | muted terminal/editor tones |
| `?sky=neon` | neon | saturated modern accents |

Examples:

- `https://miniflux.athanor.local/?sky=signal`
- `https://miniflux.athanor.local/?sky=vintage`
- `https://miniflux.athanor.local/?sky=neon`

The query parameter is read once by custom JS and stored only in the DOM as
`html[data-sky-palette]`; it is not persisted server-side. Bookmark the suffix
that feels fastest for triage. Unmatched categories keep the default sky-blue
treatment.

## Code and configuration fields

`lightweight-highlighter.js` stays a hand-written tokenizer over `pre`/`code`
text nodes. It reuses the existing `tok-*` classes and sky-blue variables and
adds one `tok-field` class for line-leading `key: value` and `KEY=value`
config fields. The negative lookahead skips URLs and `==` comparisons so a URL
does not become a field highlight. Code blocks gain a sky-blue left edge, and
`pre > code` no longer double-borders the block. Blocks over 120 KB are skipped.
No `innerHTML`, `eval`, CDN, import or external request is used.

## Feed images: primary-source check

**Answer: feed images are already displayed by Miniflux, and absolute HTTP
media URLs are already routed through its media proxy by default.** This lane
adds no server-side image injection and no new fetch path.

Evidence from primary Miniflux 2.3.5 sources:

- [Official configuration docs](https://miniflux.app/docs/configuration.html):
  `MEDIA_PROXY_MODE` defaults to `http-only` (`all`, `none` are the other
  values); `MEDIA_PROXY_RESOURCE_TYPES` defaults to `image`; an empty
  `MEDIA_PROXY_CUSTOM_URL` means Miniflux does the proxying.
- [Template `views/entry.html` L285](https://github.com/miniflux/v2/blob/2.3.5/internal/template/templates/views/entry.html#L285):
  authenticated entry content is rendered as `safeHTML (proxyFilter .entry.Content)`.
- [Template functions L77-L85](https://github.com/miniflux/v2/blob/2.3.5/internal/template/functions.go#L77-L85):
  `proxyFilter` is `mediaproxy.RewriteDocumentWithRelativeProxyURL`, and
  `proxyURL` applies the same mode/resource-type rule to enclosure images.
- [Media proxy rewriter L38-L61](https://github.com/miniflux/v2/blob/2.3.5/internal/mediaproxy/rewriter.go#L38-L61)
  rewrites `img`, `picture source` and `srcset` (plus video posters);
  [L109-L124](https://github.com/miniflux/v2/blob/2.3.5/internal/mediaproxy/rewriter.go#L109-L124)
  shows `all` proxies HTTP and HTTPS, while `http-only` proxies HTTP only.

The local workload (`apps/miniflux/base/helm-release.yaml`) declares no
`MEDIA_PROXY_*` environment variable, so those defaults apply: HTTP image URLs
in feed content go through Miniflux's media-proxy endpoint, while HTTPS images
are displayed directly by the browser. Feed icons use the separate
`/feed-icon/...` route, not the media proxy. Missing images are therefore a
feed-content, mode or egress question — not a missing UI injection hook.
Changing `MEDIA_PROXY_MODE=all` would be a separate workload decision.

## Assets and reconciliation

- `apps/miniflux/assets/sky-blue.css`: 3,979 bytes.
- `apps/miniflux/assets/lightweight-highlighter.js`: 4,196 bytes.
- Combined: 8,175 bytes, under the 10 KB budget asserted by the hermetic test.

Both paths are unchanged, so neither `user-settings.yaml` nor
`miniflux-user-settings-reconcile.sh` needed an edit. Miniflux injects the
user's stylesheet and custom JS inline on the authenticated page
([layout L27-L32](https://github.com/miniflux/v2/blob/2.3.5/internal/template/templates/common/layout.html#L27-L32));
the reconciler still compares SHA-256 hashes and sends the exact text through
`PUT /v1/users/{userID}`, including multiline content via jq base64 round-trip.

## Validation

```sh
node --check apps/miniflux/assets/lightweight-highlighter.js
shellcheck scripts/miniflux-user-settings-reconcile.sh tests/scripts/test-miniflux-user-settings.sh
tests/scripts/test-miniflux-user-settings.sh
git diff --check
```

The hermetic suite checks the palette, category/emoji mapping, DOM-safe token
construction, absence of external requests/`innerHTML`/`eval`, 4.5:1 contrast on
both surfaces, the byte budget, and the existing multi-user API/base64 behavior
without a live token or network.
