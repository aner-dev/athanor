# Visual Identity — Decorative Alchemy Layer (standard)

**Status:** standard. **Decided:** 2026-11-01. **Decider:** Aner.
**Promotes:** `docs/research/alchemy-topology.md` (status: research) to normative
for everything below. The research doc stays as history; this file governs.

## Scope

This is the decorative layer: emblem, palette, tagline, banner. It governs how
the homelab *looks and names itself in prose* — never how it *runs*.

## Hard boundary (load-bearing, user-decided 2026-11-01)

1. Alchemy lives in display names, doc headers, taglines, site theme, and
   README narrative. That is the complete list of places it may live.
2. Alchemy NEVER lives in identifiers (workload/component names, label keys,
   secret paths, selectors) or in architecture descriptions. No operational
   metaphors: never write that Flux calcinates, Longhorn endures fire, or any
   component transmutes anything. Components do what their technical docs say.
3. Decorative terms NEVER enter `docs/conventions/ubiquitous-language.md`.
   The canonical glossary stays clean; this file is the only home of the
   decorative vocabulary.

## Decided vocabulary

- **athanor** — the slow furnace that holds steady heat over a sealed vessel.
  Names the platform, never the person (see research doc identifier triad).
  Motto: *steady heat, sealed vessel.*
- **Mercury ☿** — the emblem. Construction: crescent bowl + circle + cross
  (cf. Wikimedia `Mercury symbol.svg`). Rationale: Mercurius is beginning,
  middle, and end of the Work (prima materia, process, stone — Jung,
  *Alchemical Studies*); tria prima's volatile spirit (mind, life force), the
  mediator that turns opposites into transformation — motion, not arrival.
  Rejected: ☉ Sun (the goal, static), 🜍 Sulfur (half the story, one-sided),
  ouroboros (overused in tech). Supersedes the research doc's alembic motif
  (2026-11-01).
- **Palette** (from `docs/media/`): ember `#e8a33d`, parchment `#f3ecdd`,
  umber `#4a3418`, bronze `#8a6a2f`, flame `#b3551e`; wordmark gold `#f5d67f`
  (dark) with a background-color halo stroke (`paint-order: stroke`) so the
  lettering holds against the glow. Dark variant: gold on near-black
  `#14100b`. Light variant: umber on parchment.
- **Tagline:** *steady heat · sealed vessel.* `Solve et coagula` is DEFERRED —
  footnote at most, never the README tagline (open question carried from research).

## Source of truth

- `docs/media/` holds the banner: `banner.svg` (dark, default) +
  `banner-light.svg` (light), 1600×640, hand-authored SVG text. SVG is
  preferred (diffable, tiny); PNG allowed by contract, binaries are not.
- `docs/media/logos/` holds vendored upstream project icons (official SVG
  where one exists; SOPS, ddns-updater, portfolio-site and quartz have
  none and stay text-only). Icons that are invisible on one theme ship a
  `<picture>` pair (`coder`, `openbao`, `opentelemetry`); the rest are
  single color marks verified on dark + light.
- The root README references them via `<picture>` (dark/light) with an
  `<img>` fallback — Forgejo support for `picture` is unverified, the
  fallback is the guarantee.
- Contract: `scripts/check-media.sh` (allowlist, 512 KiB cap, well-formed
  SVG, no dangling refs) + `media-signal` SIGNAL job in `pr-gate.yaml`.
  Promotion to GATE needs a recorded green streak on main first.

## Per-surface rules

- **Root README:** done (banner + name note + tagline). Technical sections
  stay literal.
- **Portfolio `/about` + `/colophon`:** may carry furnace/Work language
  (research scope guard). All other routes stay plain.
- **Future `src/` UI projects:** MAY reuse the palette and the ☿ emblem;
  MUST NOT mint competing symbols or mottos without amending this file.
  Decorative inheritance is opt-in reuse, never per-project improvisation.

## Rejected (recorded, with reason + date)

- **vessel→workload mapping table** (research doc §Mapping: Alembic=status-api,
  Crucible=Longhorn, Azoth=Flux…): REJECTED 2026-11-01 — it puts alchemy
  terminology inside technical documentation. May be revisited only as
  portfolio-colophon framing, never as component naming.
- **Alembic as motif:** superseded by ☿ 2026-11-01 (same date, same decision).
