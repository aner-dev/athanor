---
name: diagram-authoring
description: >
  Trigger: new or edited architecture/request-path diagram, hand-edited SVG,
  Excalidraw JSON in repo, Mermaid vs D2 choice, diagram drift CI failure.
  Rule: D2 in docs/diagrams/ is the only source of truth; Mermaid fenced
  blocks only for simple ADR/TIL diagrams; portfolio consumes by copy.
license: Apache-2.0
---

# Diagram authoring

Scope: homelab repo only. Rule text; the harness (`scripts/diagrams-*.sh`,
`mise run diagrams:*`) owns the mechanics.

1. **D2 for architecture/request-path.** Author in `docs/diagrams/*.d2`
   (one source per diagram). Render with `mise run diagrams:render` —
   never hand-edit any `*.svg`, never commit an Excalidraw JSON into the repo
   (Excalidraw lives out of repo per verdict).
2. **Mermaid only inline in Markdown.** Fenced ` ```mermaid ` blocks for
   simple ADR/TIL diagrams — Forgejo renders them where they are read.
   Anything ending up in the portfolio or needing dense layout is D2, not Mermaid.
3. **Portfolio consumes by copy.** Zola serves only
   `src/portfolio-site/static/img/`; that dir is populated by mechanical
   copy from `docs/diagrams/*.svg` (render step), never by edit, never by
   reference outside the Zola dir.
4. **Verify.** `mise run diagrams:check` (re-render + diff, drift fails) and
   `zola build` in `src/portfolio-site`. A drift CI failure means the `.d2`
   changed without re-render — re-run render, don't touch the SVG.
