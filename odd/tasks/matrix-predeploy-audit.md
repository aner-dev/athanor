# Matrix selfhost + pre-deployment audit skill — pilot

Objective: answer whether Matrix selfhost needs k8s enveloping (Synapse vs Dendrite, resources, host-vs-k8s, maintenance) with a final recommendation, and ship a `pre-deployment-audit` skill from those audit questions. Branch: `pilot/matrix-predeploy-audit`. Delivery: ask-on-risk (forecast ~550 docs lines, single `type:docs` PR expected). Tests: docs-only, gates = `wt hook pre-merge --dry-run` + base-integrity.

## Specs

- **S1.** "requeriria k8s enveloping el matrix/synapse/dendrite selfhosting?"
- **S2.** "cuanta resources CPU+RAM+storage demandaria?"
- **S3.** "complejidad?"
- **S4.** "demanda de maintenance?"
- **S5.** "iria en el host sin k8s envelop? o perderiamos todo el alerts pipeline integration del homelab y demas homelab features?"
- **S6.** "synapse o dendrite, ambos? o tenemos que elegir uno? hace el analisis, documentalo y dame la recomendacion final."
- **S7.** "todas estas preguntas de 'audit' deberian servir como un 'pre-deployment audit SKILL.md', lee todo el homelab y engram para encontrar data que enriquezca esta idea, scouteá internet con sub-agente por agentic skills parecidas, y creala en un worktree separado"
- **S8.** No deploy today: docs-only. No manifests, no namespace, no cluster mutation. (`si, hace T5, pero no desplieges nada, solo si es docs`)
- **S9.** One live document per branch; lane closes by merged PR after fresh-session review, never local merge.

## Tasks

- [ ] **T1** — Matrix selfhost analysis → `docs/research/matrix-selfhost-audit.md`. `S1-S6,S8`. Route: worker A. Commit: .
- [ ] **T2** — `pre-deployment-audit` skill → `.agents/skills/pre-deployment-audit/SKILL.md`. `S7`. Route: worker B (disjoint surface from T1). Commit: .
- [ ] **T3** — Gates + consistency (pre-merge dry-run, base-integrity, skill frontmatter/shape vs existing skills). `S8,S9`. Route: parent inline. Commit: .
- [ ] **T4** — Push + `gt pr create` (`type:docs`), fresh-session review, merge token, retire. `S9`. Route: parent. Status: pending (waits human `mergeá`/`apruebo` + `limpia`).

## Log

- **L1** — "requeriria k8s enveloping el matrix/synapse/dendrite selfhosting? cuanta resources CPU+RAM+storage demandaria? complejidad? demanda de maintenance? iria en el host sin k8s envelop? o perderiamos todo el alerts pipeline integration del homelab y demas homelab features? synapse o dendrite, ambos? o tenemos que elegir uno? hace el analisis, documentalo y dame la recomendacion final. todas estas preguntas de 'audit' deberian servir como un 'pre-deployment audit SKILL.md', lee todo el homelab y engram para encontrar data que enriquezca esta idea, scouteá internet con sub-agente por agentic skills parecidas, y creala en un worktree separado"
- **L2** — Scouts done (2026-11-15): stateful norms (vendor chart else app-template, CNPG, longhorn-postgres, Recreate single-node), Synapse 1.165 vs Dendrite maintenance-only vs Conduit-family, pre-deploy skill map (composite gate over 8 existing skills, NO-GO aggregation is new). Lane `pilot/matrix-predeploy-audit` opened off `forgejo/main` @ a685d199.
