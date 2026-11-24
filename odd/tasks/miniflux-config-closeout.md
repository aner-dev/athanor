Status: Active
Lane: docs/miniflux-config-closeout
Base: forgejo/main

## Specs

S1. "Hacer el save final en Engram y analizar si necesitamos extender alguna agentic skill, cambiar alguna convention o extensión en documentación. El repaso final antes de cerrar la sesión."
S2. "dale, ejecuta todo, PR, merge, post-emrge y testing, etc"

## Tasks

T1 [x] S1-S2 — Add `docs/conventions/config-as-code-apply-proof.md` and link it from `docs/conventions/odd-plan-standard.md`; state that API-backed config merges require a separate live apply proof; route: parent inline; commit: this slice.
T2 [x] S1-S2 — Extend `.agents/skills/rss-feed-curator/SKILL.md` with the Miniflux user-settings/visual/unread surfaces and post-merge apply-proof rule without changing its name or intent; route: parent inline; commit: this slice.
T3 [x] S1-S2 — Cross-link `docs/guides/miniflux-rss-setup.md` to the reading-workflow, visual-language, RSS alternatives and post-Headscale guides; route: parent inline; commit: this slice.
T4 [ ] S1-S2 — Run doc/skill checks, open PR, fresh review, merge, post-merge proof, testing and lane cleanup; route: parent inline; commit: pending.

## Log

L1 (user, verbatim): "Hacer el save final en Engram y analizar si necesitamos extender alguna agentic skill, cambiar alguna convention o extensión en documentación. El repaso final antes de cerrar la sesión."
L2 (user, verbatim): "dale, ejecuta todo, PR, merge, post-emrge y testing, etc"
L3 (analysis): final review found three gaps: no convention stating that API-backed config-as-code merges require a separate live apply proof; `rss-feed-curator` only covers feed registry and not user-settings/visual/unread surfaces; `miniflux-rss-setup.md` is not the hub for the four new Miniflux guides. No new ADR is required unless multi-user/host-bound profiles/saved-search requirements appear.
L4 (scope guard): docs/skills only. Do not change workloads, DNS, routes, CNPs, credentials, live Miniflux state or existing skill triggers. Skill extension must preserve `rss-feed-curator` author intent and structure; no skill registry path/name change.

L5 (implementation evidence): added `docs/conventions/config-as-code-apply-proof.md`; linked it from `docs/conventions/odd-plan-standard.md`; extended `rss-feed-curator` with adjacent user-settings/visual/unread surfaces plus post-merge apply proof while preserving frontmatter, name, trigger and section order; added the related-guides hub to `miniflux-rss-setup.md`. `git diff --check` PASS and doc-link checker reported no findings in touched docs.
