# K3D Agentic Testing Infrastructure — disposable validation cluster in the agentic workflow

Branch `refine/homelab-agentic-harness` (current). Delivery: single-PR candidate. Test runner: n/a for docs/skill slices; mechanical checks: `scripts/check-odd-plan.sh`, `wt` hooks/gates.

## Problem

The agentic homelab workflow needs a disposable pre-merge Kubernetes validation cluster. Deep research (K3D + Flux + Cilium + SOPS) produced an actionable report; the worktrunk/tea agentic harness was refined (AGENTS.md operation + stacked flow + agent-executed tea merge + post-merge); agentic K3D-ish skills were surveyed (OpenShell `helm-dev-environment` closest). The loop is not yet codified as a single house skill and wired into the agentic workflow.

## Specs

- **S1** The pre-merge validation loop runs as a house skill: create K3D cluster → bootstrap Flux from a test branch → apply → validate Cilium CNPs (`cilium-dbg preflight validate-cnp`, `cilium connectivity test`) → SOPS decrypt (`sops-age`) → destroy. Knowledge sources: K3D deep research report, Flux docs, Cilium docs, existing OpenShell skill pattern.
- **S2** The refined worktrunk/tea agentic workflow components (`AGENTS.md`, `worktrunk-tea-flow/SKILL.md`, `docs/conventions/*`) gain the K3D/local-dev integration as a coherent agentic-workflow topic, resolving the harness drift found in the thorough review.

## Tasks

- T1 [x] S1 — Codify the K3D local-dev loop into a house skill (via `gentle-ai-skill-creator`, style-guide compliant). Route: delegated/inline. Evidence: `docs/til/k3d-agentic-harness-research.md`.
- T2 [x] S2 — Wire the K3D loop into the agentic workflow docs/skill (AGENTS.md + worktrunk-tea-flow + conventions) per the thorough review's gaps. Route: delegated.

## Log

- L1 (user, verbatim, 2026-10-24): "The user has a homelab K3s of a single node, managed with GitOps (Flux), Cilium as the CNI, and SOPS/Teller for secrets. The user wants to evaluate K3D as the disposable validation cluster for this purpose, and understand how to integrate it into their agentic workflow without friction. ... Exploración read-only. No instales K3D ni crees clústeres en esta sesión. - Verificá fuentes oficiales: k3d.io, fluxcd.io, docs.cilium.io, and repositories of the community. - Si un punto no está documentado, marcalo como UNKNOWN and explain what would be needed to verify it. - The report should be actionable: the user should be able to implement the flow with the exact commands and scripts."
- L2 (user, verbatim, 2026-10-24): "no hacer PR, tengo otra idea sobre workflow, asi que commiteá solamente"
- L3 (user, verbatim, 2026-10-24): "ahora fetchea flux docs. Es así como es manjeado en produccion el testing de k8s? quiero saber is estoy siguiendo best practices, dame feedback educativo y explicativo."
- L4 (user, verbatim, 2026-10-24): "ok perfeto, pero fetcheá internet para saber si no hay ya agentic skills de K3D que nos sirvan. Y si no es asi, o si debemos igual crear la nuestra, usa la skill-creator global del gentle_ai harness para hacerlo. Deberiamos redactar el plan ODD ya? revisa thoroughly el 'tea agentic harness' current del homelab, y tambien el wortrunk usage que estuvamos reifnando, ya que es 'agentic workflow' el topic global que todos estos componentes comparten"
- L5 (evidence, 2026-10-24): T1 done — house skill `k3d-local-dev` codified the disposable K3D loop (create → bootstrap Flux from test branch → apply → Cilium CNP/connectivity validate → SOPS decrypt → destroy); style-guide compliant (section order, frontmatter, concise token budget); evidence brought into branch `feat/k3d-testing-infrastructure`: `docs/til/k3d-agentic-harness-research.md` + `.agents/skills/k3d-local-dev/SKILL.md`. Handoff envelope: odd/k3d-agentic-testing-infrastructure/handoff/worker.
- L6 (evidence, 2026-10-24): T2 done — K3D/local-dev loop wired into refined agentic workflow: created `.agents/skills/worktrunk-tea-flow/SKILL.md` (activation use-when, hard rule and decision gate routing Kubernetes pre-merge validation slices through the `k3d-local-dev` house skill) and added the disposable validation loop operating boundary to `AGENTS.md`. Delegated worker attempt failed before any tool call; coordinator executed inline as fallback. Handoff envelope: odd/k3d-agentic-testing-infrastructure/handoff/worker.
