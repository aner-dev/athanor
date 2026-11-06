# Provisional starter design system — portfolio-site + personal-site

Status: provisional. Date: 2026-11-06. Owners: T9.
Spec reference: `odd/tasks/website-foundation.md` S1-S2.
This file supersedes nothing because no prior system existed: today neither
site has a single CSS custom property.

Content in English. No emojis.

## Sources

Only two sources seed this file. Every token below cites its source as a
`path` or a `URL (fetched raw 2026-11-06)`. No value in the sourced sections
was invented.

## Source A — observed foundation (https://gentlemanprogramming.com, fetched raw 2026-11-06)

| Token | Value | Source |
|---|---|---|
| `color-scheme` | `dark` | https://gentlemanprogramming.com (fetched raw 2026-11-06) |
| `theme-color` | `#1a1218` | https://gentlemanprogramming.com (fetched raw 2026-11-06) |
| `--st-base` | `#1a1218` | https://gentlemanprogramming.com (fetched raw 2026-11-06) |
| `--gentlepi-logo-fresh` | `#ff8ace` | https://gentlemanprogramming.com (fetched raw 2026-11-06) |
| `--herdr-accent` | `#f095c8` | https://gentlemanprogramming.com (fetched raw 2026-11-06) |
| `--st-surface0` | `#20161e` | https://gentlemanprogramming.com (fetched raw 2026-11-06) |
| `--st-surface1` | `#241822` | https://gentlemanprogramming.com (fetched raw 2026-11-06) |
| `--st-overlay0` | `#342230` | https://gentlemanprogramming.com (fetched raw 2026-11-06) |
| `--herdr-text` | `#f6eff3` | https://gentlemanprogramming.com (fetched raw 2026-11-06) |
| muted text | `#a78e9b` | https://gentlemanprogramming.com (fetched raw 2026-11-06) |
| muted-dim text | `#76616b` | https://gentlemanprogramming.com (fetched raw 2026-11-06) |
| `--font-mono` | `"IosevkaTerm NF", "JetBrains Mono", ui-monospace, monospace` | https://gentlemanprogramming.com (fetched raw 2026-11-06) |

Usage notes (observed, not invented): dark-first mono system; rose is the
accent; base-to-overlay is the surface hierarchy; muted tones are secondary
text only.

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

- CSS property names for the two Source A muted values, which the source
  lists as values only: `--muted: #a78e9b`, `--muted-dim: #76616b`.
  Provisional names, sourced values.
- CSS property names for the Source B palette: `--ember`, `--parchment`,
  `--umber`, `--bronze`, `--flame`, `--gold`, `--near-black`. Provisional
  names, sourced values.

- Type scale (mono stack from Source A): step-down `0.8125rem`, body `1rem`
  (line-height 1.6), large `1.25rem`, h3 `1.25rem`, h2 `1.625rem`,
  h1 `2.25rem` (headings line-height 1.2). Provisional.
- Spacing scale: `0.25rem`, `0.5rem`, `1rem`, `1.5rem`, `2.5rem`, `4rem`.
  Provisional.
- Radius: small `4px`, medium `8px`, large `12px`. Provisional.
- Measure: body text `65ch` for `portfolio-site`, `44rem` for
  `personal-site` (records the current divergence; T9 picks one or ratifies
  both). Provisional.
- Borders: `1px solid` using `--st-overlay0` on dark surfaces.
  Provisional.
- Focus ring: `2px solid` rose `--gentlepi-logo-fresh` with `2px` offset,
  always visible on `:focus-visible`. Provisional.
- Nav rule: mono nav bar, site name left, route links right, current route
  marked with `aria-current="page"`, rose underline on the active link.
  Provisional.
- Footer rule: mono footer with tagline `steady heat · sealed vessel`,
  route links, and a colophon link; muted text on base. Provisional.
- Code rule: inline code uses the mono stack on `--st-surface1` with rose
  text; code blocks add medium radius and overlay border. Provisional.
- Link rule: links use rose `--herdr-accent`, underline on hover and focus.
  Provisional.

## Wiring

- Both site stylesheets open with the same `:root` block — Source A tokens in
  source order, then the Source B palette — after a short header comment. The
  block is byte-identical in `src/portfolio-site/static/css/style.css` and
  `src/personal-site/static/css/style.css`; a reviewer diffs the two blocks and
  sees zero divergence. Layout, measure, nav shape, and copy stay per site.
- Every rule that rests on a provisional value above carries a
  `/* provisional (T9) */` comment at the point of use.

## Gaps

1. No `og-image.png` asset exists though templates reference a shared
   `og:image`; social previews fail closed until an image ships.
2. No light-mode direction decided: Source A is dark-first and the
   `color-scheme` is dark; Source B names a light variant (umber on
   parchment) but no site wires it.
3. `portfolio-site` vs `personal-site` divergence: measure `65ch` vs
   `44rem` (kept, not converged); footer identity is now wired from
   `config.extra.author_name`/`author_handle` on the portfolio site and
   stays a per-site line on the personal site; the portfolio 404 copy is
   real, the hero/landing copy is still `TODO-T9`.
4. No `aria-current="page"` marker on nav links yet: the nav rule names it,
   but wiring it needs per-route current-page logic that T9 owns.
