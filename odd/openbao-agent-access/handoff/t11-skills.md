# Handoff T11 — skills sin gh pelado (worker mwdzizfm-3-drfu)

S9 + S11. Ningún skill/doctrina enseña `gh` pelado.

Changes:
- `.agents/skills/gh-core/SKILL.md`, `gh-issues/SKILL.md`, `gh-notifications/SKILL.md`: ejemplos a `mise run gh:agent -- …` / `scripts/gh-harness.sh --credential … run …`; human-only a wrapper directo.
- `docs/conventions/github-cli-standard.md`: §1 harness-prefixed obligatorio; invariante keyring solo cuando materializado; fallback empty-dir como forbidden path con guard citado; fix doble `run`.

Checks: rg `^gh (api|issue|repo|search)` cero hits en 4 superficies y repo-wide; fences balanceados; diff-check limpio; check-odd-plan PASS (at worker time); conflicto `--profile human` + clase agente verificado exit 2.

Riesgo: docs describen contrato post-T8/T9; si ese default revierte, §1/§2 quedan stale.
