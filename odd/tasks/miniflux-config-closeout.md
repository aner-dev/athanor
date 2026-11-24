# Miniflux config-as-code closeout — capture apply-proof, skill and guide extensions

This docs/skills lane closes the final review. The repo lacks an explicit rule that an API-backed config-as-code merge is not a live apply proof; `rss-feed-curator` does not route the adjacent user-settings/visual/unread surfaces; and the Miniflux setup guide is not yet the hub for the new guides.

Status: Active. Date: 2026-11-24.
Branch `docs/miniflux-config-closeout` from `forgejo/main` `bcc02ff3f`. Delivery: `single-pr`. Test runner: `scripts/check-doc-links.sh`, `scripts/check-odd-plan.sh`, `scripts/check-base-integrity.sh`.
Lane: none (docs/skills only; no workload, DNS, route or live config change).

## Specs

- **S1** "Hacer el save final en Engram y analizar si necesitamos extender alguna agentic skill, cambiar alguna convention o extensión en documentación. El repaso final antes de cerrar la sesión."
- **S2** "dale, ejecuta todo, PR, merge, post-emrge y testing, etc"

## Tasks

- T1 [x] S1-S2 — Add `docs/conventions/config-as-code-apply-proof.md` and link it from `docs/conventions/odd-plan-standard.md`. Route: inline. Commit: `2691c53b`.
- T2 [x] S1-S2 — Extend `.agents/skills/rss-feed-curator/SKILL.md` with the adjacent user-settings/visual/unread surfaces and apply-proof rule, preserving frontmatter, name and trigger. Route: inline. Commit: `2691c53b`.
- T3 [x] S1-S2 — Cross-link `docs/guides/miniflux-rss-setup.md` to the reading-workflow, visual-language, RSS alternatives and post-Headscale guides. Route: inline. Commit: `2691c53b`.
- T4 [ ] S1-S2 — Run gates, open PR, fresh review, merge, post-merge proof, testing and lane cleanup. Route: inline. Commit: pending.

## Log

- L1 (user, verbatim, 2026-11-24): "Hacer el save final en Engram y analizar si necesitamos extender alguna agentic skill, cambiar alguna convention o extensión en documentación. El repaso final antes de cerrar la sesión."
- L2 (user, verbatim, 2026-11-24): "dale, ejecuta todo, PR, merge, post-emrge y testing, etc"
- L3 (decision, 2026-11-24): no new ADR. The gaps are documentation and skill routing: apply-proof convention, adjacent Miniflux surfaces in `rss-feed-curator`, and guide cross-links.
- L4 (scope guard, 2026-11-24): docs/skills only. No workload, DNS, route, CNP, credential, live Miniflux state or skill name/trigger change.
- L5 (evidence, 2026-11-24): added `docs/conventions/config-as-code-apply-proof.md`, linked it from `docs/conventions/odd-plan-standard.md`, extended `rss-feed-curator` and added a related-guides hub to `miniflux-rss-setup.md`. `git diff --check` PASS; touched docs had no doc-link findings.
- L6 (evidence, 2026-11-24): T1 completed inline; handoff envelope `odd/miniflux-config-closeout/handoff/convention` — new convention and ODD pointer committed.
- L7 (evidence, 2026-11-24): T2 completed inline; handoff envelope `odd/miniflux-config-closeout/handoff/skill` — adjacent surfaces and apply-proof rule added without changing skill name or trigger.
- L8 (evidence, 2026-11-24): T3 completed inline; handoff envelope `odd/miniflux-config-closeout/handoff/guide` — related-guides hub added to the Miniflux setup guide.
