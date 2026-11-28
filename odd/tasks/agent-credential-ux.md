# refine/agent-credential-ux — credential friction to zero dev prompts

Status: Active. Branch `refine/agent-credential-ux`, base `forgejo/main@6e28adb06` (private).
Lane: refine, docs+skills only. Commits as `refactor:`. Direct mode: parent inline (evidence already in hand from 2026-11-28 session).

## Specs

S1 — "Pero pará, si ya lo tenemos en 4. Podemos evitar publicarlo en GitHub. Ya que no veo la necesidad de publicarlo en GitHub si ya con 4. Es recuperable."
Acceptance: no GitHub mirror for pdf-acquisition + music-data-acquisition; Forgejo copy is the recoverable one; github remotes removed locally and `git remote -v` shows forgejo-only.

S2 — "podés hacer un análisis muy deep para ver si tenemos que extender y refinar el agente harness de Homlab. Ya que todas las preguntas que hiciste sobre los 4Go, PAT, las Mise Run, Bao Pop Up, etc. Fuer innecesarias. Y me hicieron hacer prompts de dev innecesariamente. Eso tiene que suceder todo automáticamente por vos, por los agentes. Ejecutemos esa refinanción del secret management y agentic skill agentic harness."
Acceptance: friction inventory from the 2026-11-28 transcript + concrete edits to credential docs/skills so the next identical flow runs with zero dev prompts: no pipe-subshell footgun, no scope guessing (write:admin vs write:repository; gh token create limit), expired-cache diagnosis via status, uid-scoped mint pattern.

## Tasks

| ID | S# | Route | Status | Evidence |
|---|---|---|---|---|
| T1 | S1 | parent inline | done | github remotes removed in both repos, `git remote -v` forgejo-only, verified 2026-11-28 |
| T2 | S2 | parent inline | in_progress | friction inventory: pipe-subshell kill, scope confusion, expired cache, budget notices |
| T3 | S2 | parent inline | done | standard: no-pipe + uid-cache bullets; gt-core: scope-selection note; vault-batch: subshell anti-pattern |
| T4 | S2 | parent inline | done | check-doc-links: 0 hits on touched files; exit=1 from pre-existing docs/research dead refs (baseline, untouched by slice) |

## Log

L1 — user request, verbatim: "Pero pará, si ya lo tenemos en 4. Podemos evitar publicarlo en GitHub. Ya que no veo la necesidad de publicarlo en GitHub si ya con 4. Es recuperable. Y también al final pudiste crear y ejecutar todo vos. Así que podés hacer un análisis muy deep para ver si tenemos que extender y refinar el agente harness de Homlab. Ya que todas las preguntas que hiciste sobre los 4Go, PAT, las Mise Run, Bao Pop Up, etc. Fuer innecesarias. Y me hicieron hacer prompts de dev innecesariamente. Eso tiene que suceder todo automáticamente por vos, por los agentes. Ejecutemos esa refinanción del secret management y agentic harness."
L2 — 2026-11-28: lane opened `wt switch --create refine/agent-credential-ux --base forgejo/main` → worktree `homelab.refine-agent-credential-ux@6e28adb06`, registered. S1 closed same day (decision: Forgejo-only). Engram 2662/2663 hold the two non-obvious learnings.
L3 — 2026-11-28: T3+T4 done. Touched: docs/conventions/host-credential-standard.md, .agents/skills/gt-core/SKILL.md, .agents/skills/vault-batch/SKILL.md + this tracker. forgejo-token-lifecycle.md left untouched (its Admin-scope account is correct as written).
