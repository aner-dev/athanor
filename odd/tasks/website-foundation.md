# Website foundation from gentlemanprogramming.com — baseline for src/ sites

Portfolio-site and personal-site ship skeleton styling; adopt the gentlemanprogramming.com dark mono foundation as a provisional shared baseline, then translate it into Zola templates per site.

Status: Active. Date: 2026-11-06 (last Status change).

Branch `feat/website-foundation` from `forgejo/main` `799f571b074353e733e5e7791d056ee6a84e0f28`. Delivery: `ask-on-risk`. Test runner: `none (ODD plan document; code tasks verify with `zola build` + `wt hook pre-merge --dry-run`)`.
Lane: none (no k8s manifests in this diff; src/ static sites + design docs only, IaC validation does not trigger on src/-only changes).

## Problem

`src/portfolio-site/static/css/style.css:1-4` is 3 rules with `TODO-T9`; `src/portfolio-site/THEME.md:1-13` decides custom minimal templates with zero vendored theme. Canonical tokens exist but are unwired (`docs/conventions/visual-identity.md` palette). The user loves how `https://gentlemanprogramming.com` looks and asks to use its 'foundation' as baseline. A `design/system.md` sync today would invent tokens — so this plan seeds a provisional starter from observed foundation + visual-identity, marks it provisional/T9-owned, and translates it per site without breaking frozen routes or Tera strictness.

## Specs

- **S1** Use the gentlemanprogramming.com 'foundation' as baseline for `portfolio-site` and every website under `src/`. Check: provisional `design/system.md` + `design/system.html` exist in the feature worktree, seeded ONLY from observed values (foundation `:root` tokens + `docs/conventions/visual-identity.md` palette), every invented value marked provisional, zero hallucinated tokens presented as project tokens.
- **S2** Foundation source is `https://gentlemanprogramming.com` as fetched 2026-11-06: dark-first mono system — `color-scheme:dark`, `--st-base:#1a1218`, `theme-color #1a1218`, rose accent `--gentlepi-logo-fresh:#ff8ace` / `--herdr-accent:#f095c8`, surfaces `--st-surface0:#20161e` / `--st-surface1:#241822` / `--st-overlay0:#342230`, text `--herdr-text:#f6eff3` + muted `#a78e9b` / `#76616b`, `--font-mono:"IosevkaTerm NF", "JetBrains Mono", ui-monospace, monospace`. Check: starter cites these exact values with source `fetched raw 2026-11-06`, no external URLs/CDNs/fonts copied into artboards.
- **S3** Constraint: `src/portfolio-site/THEME.md` decision holds — custom minimal templates, no third-party theme vendored, `tabi` only as reference for the writing/blog surface. Check: no `theme = "<name>"` added to any `config.toml`, no vendored theme directory, `zola build` stays network-free.
- **S4** Constraint: Tera 0.23 strictness + frozen routes (`docs/portfolio/content-spec.md` §1: `/ /cv /architecture /decisions /incidents /projects /status /writing /about /colophon`; adding/renaming a route needs a T2 amendment first) + per-route OG/canonical wiring in `templates/base.html:12-31`. Check: `zola build` green, no `{{`/`{%` inside Markdown bodies, every route still renders og:title/og:description/og:url/og:type + shared og:image or fails closed with the missing route named.
- **S5** Constraint: `src/` lane (ADR-074) — Flux blindness (`rg "src/" apps clusters infrastructure` returns nothing), no secrets in `src/`, one behavior per image. Check: blindness grep clean, no values added under `src/`, Containerfile untouched by this plan.
- **S6** Full-delegation mandate: this plan touches 3+ areas (foundation tokens, portfolio-site, personal-site) so implementation runs as coordinator + parallel scouts. Check: coordinator writes ZERO source edits before scouts return `path:line` evidence; scouts return evidence only; coordinator synthesizes; each task records its commit SHA in this doc.
- **S7** Close-out: work-unit commit #1 is this plan on `feat/website-foundation`; later slices stay ~400 authored lines, Conventional Commits, GPG-signed + `Signed-off-by`, PR via `gt` against `forgejo` with one `type:*` label, merge only after fresh-session review. Check: `scripts/check-base-integrity.sh --base forgejo/main --all` green before push, `scripts/check-odd-plan.sh` green for this file.

## Tasks

- T1 [ ] S1, S2 — Scouts return file:line evidence for portfolio-site + personal-site styling surfaces. Route: delegated (2 parallel `gentle-ai-explore`: one per site; evidence only, zero edits).
- T2 [ ] S1, S2, S3 — Writer lands provisional `design/system.md` + `design/system.html` from observed foundation + visual-identity, marked provisional/T9-owned with gap list. Route: delegated (one bounded `gentle-ai-worker`, allowed surfaces `src/portfolio-site/design/**` only).
- T3 [ ] S3, S4, S5 — Translate chosen foundation direction into portfolio-site Tera templates + static CSS, OG/canonical intact, blindness grep clean. Route: delegated (one bounded writer, surfaces `src/portfolio-site/templates/**`, `src/portfolio-site/static/css/**`).
- T4 [ ] S1, S3 — Align personal-site to the same foundation without breaking its routes; report divergences, don't force convergence. Route: delegated (one bounded writer, surfaces `src/personal-site/templates/**`, `src/personal-site/static/**`).
- T5 [ ] S6, S7 — Reconcile evidence per S#, record commits, run base-integrity + odd-plan checks, report verified outcome + next step. Route: inline (coordinator synthesis, no source edits).

## Log

- L1 (user, verbatim, 2026-11-06): "fetchea https://gentlemanprogramming.com, me encanta la manera en la que se ve. Podemos usar su 'foundation' como baseline para el portfolio-site y todos los website de src/? luego de recolectar esa informacion, crea el plan ODD en el worktree nuevo creado por vos asi ejecuto"
- L2 (evidence, 2026-11-06): Foundation fetched (readable + raw). Observed `:root` tokens: `--st-base:#1a1218`, rose `#ff8ace`/`#f095c8`, surfaces `#20161e`/`#241822`/`#342230`, text `#f6eff3` + muted `#a78e9b`/`#76616b`, mono stack IosevkaTerm/JetBrains Mono, `color-scheme:dark`, `theme-color #1a1218`. Prior scout map: `style.css:1-4` skeleton, zero `--*` tokens, 7x `TODO-T9`, OG wiring real but `og-image.png` missing. Verdict: sync would invent — provisional starter instead.
- L3 (process, 2026-11-06): Worktree `feat/website-foundation` created via `wt switch --create feat/website-foundation --base forgejo/main` from `799f571b074353e733e5e7791d056ee6a84e0f28` (new branch, private, no upstream — rebase allowed per update-strategy rule 4). This doc is commit #1 candidate. Next: commit, then execute T1 scouts.
