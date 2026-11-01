# Feature: documentation-as-code — formalize the D2 harness

`docs/diagrams/*.d2` + committed SVGs already exist de facto (d2 0.9.0 pinned
via mise, ~19 sources incl. the portfolio's flux-layers/request-path). What's
missing: a render target, a drift check, a CI gate, and a skill rule. This
feature adds the harness, not the practice.

Out of scope: new diagrams, Excalidraw integration (out of repo per verdict),
Mermaid site-side rendering (Forgejo-native only for ADRs/TILs), any site
copy changes.

## Specs

- **S1 (research verdict, 2026-11-01):** "D2 primario para todo lo que termina
  en el portfolio o necesita layout denso. Mermaid solo inline en Markdown que
  se lee en Forgejo (ADRs/TILs simples). Excalidraw fuera del repo."
- **S2 (single-source rule):** `docs/diagrams/*.d2` is the only source of
  truth; committed SVGs beside them; the portfolio consumes by mechanical
  copy into `src/portfolio-site/static/img/`, never by edit, never by
  reference outside the Zola dir.
- **S3 (drift is a CI failure):** re-render + diff; any divergence fails the
  scoped gate. No hand-edited SVGs, no uncommitted re-renders.
- **S4 (no new runtime):** d2 comes from the existing mise pin (0.9.0);
  no Node/Java/service added to the toolchain or CI image.

## Tasks

- [x] **T1 — Render + check targets.** Route: inline. Done in a94121a6. `mise run
  diagrams:render` (loop `d2` over `docs/diagrams/*.d2` + copy the
  portfolio-consumed SVGs to `src/portfolio-site/static/img/`) and
  `diagrams:check` (re-render to temp + diff, exit non-zero on drift).
  Checks: render is idempotent (second run = no diff); check fails when
  a `.d2` changes without re-render; `zola build` green after copy.
- [x] **T2 — CI drift gate.** Route: inline. Done in cdca870f (SIGNAL, adr-lint detect-then-if pattern). Path-scoped job on
  `docs/diagrams/**` + `src/portfolio-site/static/img/**` running
  `diagrams:check` (SIGNAL or GATE per repo doctrine — record the choice
  with the baseline argument). Checks: green on clean tree; red on
  synthetic drift (prove by temporarily editing one `.d2`, then revert);
  gate stays silent on unrelated PRs.
- [x] **T3 — `diagram-authoring` skill rule.** Route: inline. Done in 4d031eeb. Short rule
  text in the skills location: D2 for architecture/request-path in
  `docs/diagrams/` (never hand-edit SVG, never Excalidraw JSON in repo);
  Mermaid fenced blocks only for simple ADR/TIL diagrams (Forgejo renders
  them); portfolio consumes by copy; verify with `diagrams:check` +
  `zola build`. Checks: rule file exists at the canonical skill path;
  an agent following it blind produces a renderable `.d2` + green check.

## Log

- **L1 (pedido original, 2026-11-01):** formalizar D2-as-code (D2 primario +
  Mermaid fallback) con research previo: tabla por tipo, veredicto, spec
  mínima, riesgos. Research delivered same session: D2 ya es el estándar
  de facto (~19 fuentes, binario pineado); falta solo el harness.
- **L2 — Deferred (cross-branch):** adding the D2-verdict as RSS backlog
  candidate in `docs/portfolio/writing-pipeline.md` Appendix A waits until
  sibling branch `feat/portfolio-website` lands — that file doesn't exist
  on this base (`forgejo/main`), and creating a duplicate here would
  conflict at merge. Do NOT create it in this worktree.
