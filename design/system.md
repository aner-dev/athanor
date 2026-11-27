# Design system — own blue-violet foundation for `src/` sites

Status: provisional. Date: 2026-11-07. Owners: T9.
Spec reference: `odd/tasks/website-foundation.md` S1-S2.
History: the prior pink-on-dark starter direction is fully replaced and superseded by this foundation.

Content in English. No emojis.

## Sources

Only two sources seed the normative tokens below.

- Source A (normative foundation): authored 2026-11-07 (L10), dark-first mono
  system, blue-based leaning violet. Contrast measured by the coordinator.
- Source B (project palette): `docs/conventions/visual-identity.md:32-38`.

No other source was used. No external URL, CDN, remote font, or copied artboard
is part of this foundation.

## Normative tokens (Source A — authored 2026-11-07 (L10))

| Token | Value | Source | Role |
|---|---|---|---|
| `color-scheme` | `dark` | authored 2026-11-07 (L10) | page scheme |
| `theme-color` | `#14122b` | authored 2026-11-07 (L10) | browser chrome |
| `--bg-base` | `#14122b` | authored 2026-11-07 (L10) | page ground |
| `--bg-surface0` | `#1b1840` | authored 2026-11-07 (L10) | cards, nav, footer |
| `--bg-surface1` | `#232055` | authored 2026-11-07 (L10) | raised wells, code blocks |
| `--bg-overlay` | `#38336f` | authored 2026-11-07 (L10) | borders, hover wash |
| `--text` | `#edeafa` | authored 2026-11-07 (L10) | body text |
| `--muted` | `#aaa5d2` | authored 2026-11-07 (L10) | secondary text |
| `--muted-dim` | `#76616b` | authored 2026-11-07 (L10) | large/display text only, fails AA-normal |
| `--accent-violet` | `#a78bfa` | authored 2026-11-07 (L10) | inline code text, focus ring, active-nav underline |
| `--accent-blue` | `#7aa8ff` | authored 2026-11-07 (L10) | links |
| `--font-mono` | `"IosevkaTerm NF", "JetBrains Mono", ui-monospace, monospace` | authored 2026-11-07 (L10) | mono stack (generic stack, kept) |

Measured contrast (coordinator-verified, all AA-normal except dim):
text/base 15.42, text/surface0 14.19, muted/surface0 7.21, muted/base 7.84,
blue/base 7.71, blue/surface0 7.09, violet/surface1 5.48, violet/surface0 6.17,
dim/surface0 3.97 (large/display only).

Role mapping (normative): links use accent-blue; inline code text uses
accent-violet on surface1; the focus ring is 2px accent-violet with 2px offset;
the active-nav underline is accent-violet; the footer tagline uses `--muted`
because dim fails AA at small sizes.

## Source B — project palette (docs/conventions/visual-identity.md:32-38)

| Token | Value | Source |
|---|---|---|
| ember | `#e8a33d` | `docs/conventions/visual-identity.md:32-38` |
| parchment | `#f3ecdd` | `docs/conventions/visual-identity.md:32-38` |
| umber | `#4a3418` | `docs/conventions/visual-identity.md:32-38` |
| bronze | `#8a6a2f` | `docs/conventions/visual-identity.md:32-38` |
| flame | `#b3551e` | `docs/conventions/visual-identity.md:32-38` |
| wordmark gold | `#f5d67f` | `docs/conventions/visual-identity.md:32-38` |
| near-black | `#14100b` | `docs/conventions/visual-identity.md:32-38` |
| tagline | `steady heat · sealed vessel` | `docs/conventions/visual-identity.md:32-38` |

Usage notes (from the same section): wordmark gold is the dark-variant
display colour on near-black; light variant is umber on parchment; the
palette governs display names, taglines, and site theme only, never
identifiers or architecture.

## Provisional values (T9 owns ratification)

Everything in this section is provisional — invented for the starter, T9
owns ratification. None of it is a project token.

- Type scale (mono stack `--font-mono`): step-down `0.8125rem`, body `1rem`
  (line-height 1.6), large `1.25rem`, h3 `1.25rem`, h2 `1.625rem`,
  h1 `2.25rem` (headings line-height 1.2). Provisional.
- Spacing scale: `0.25rem`, `0.5rem`, `1rem`, `1.5rem`, `2.5rem`, `4rem`.
  Provisional.
- Radius: small `4px`, medium `8px`, large `12px`. Provisional.
- Measure: body text `65ch` for `portfolio-site`, `44rem` for
  `personal-site` (records the current divergence; T9 picks one or ratifies
  both). Provisional.
- Borders: `1px solid` using `--bg-overlay` on dark surfaces.
  Provisional.
- Focus ring: `2px solid` accent-violet `--accent-violet` with `2px` offset,
  always visible on `:focus-visible`. Provisional.
- Nav rule: mono nav bar, site name left, route links right, current route
  marked with `aria-current="page"`, accent-violet underline on the active
  link. Provisional.
- Footer rule: mono footer with tagline `steady heat · sealed vessel`
  set in `--muted` on `--bg-surface0`, plus route links and a colophon link.
  Provisional.
- Code rule: inline code uses the mono stack on `--bg-surface1` with
  accent-violet text; code blocks add medium radius and an overlay border.
  Provisional.
- Link rule: links use accent-blue `--accent-blue`, underline on hover and
  focus. Provisional.

## Wiring

The canonical `:root` block both sites share:

```css
:root {
  color-scheme: dark;
  --bg-base: #14122b;
  --bg-surface0: #1b1840;
  --bg-surface1: #232055;
  --bg-overlay: #38336f;
  --text: #edeafa;
  --muted: #aaa5d2;
  --muted-dim: #76616b;
  --accent-violet: #a78bfa;
  --accent-blue: #7aa8ff;
  --font-mono: "IosevkaTerm NF", "JetBrains Mono", ui-monospace, monospace;
}
```

`theme-color` is `#14122b`. Footer tagline uses `--muted`, never
`--muted-dim`, at small sizes.

## Gaps

1. No `og-image.png` asset exists though templates reference a shared
   `og:image`; social previews fail closed until an image ships.
2. `aria-current` marking on the active nav link is still pending per site.
3. No light-mode direction decided: this foundation is dark-first with
   `color-scheme: dark`; Source B names a light variant (umber on
   parchment) but no site wires it.
