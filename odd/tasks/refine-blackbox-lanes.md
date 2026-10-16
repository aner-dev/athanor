# refine/blackbox-lanes — ODD task (tiny)

Objective: delete the redundant blackbox probe lane — live
`ccnp-metrics-target-ingress` already opens ALL-PORTS from
blackbox-exporter to every `metrics-scrape=true` namespace.

Scope: ONE file — `apps/atuin/base/networking/cnp.yaml`, rule 3
(`prometheus-blackbox-exporter` → `:8888`) ONLY. The vmagent lane
(rule 2) and all other workloads' vmagent lanes are OUT (follow-up,
higher risk — includes the headscale gotcha class).

Evidence the removal is neutral (re-verified live 2026-10-16 in-worktree):
- Live pod carries `app.kubernetes.io/name: prometheus-blackbox-exporter`
  (lane matches — redundant, not dead).
- Live CCNP allows all ports from it to `metrics-scrape` namespaces.
- `apps/atuin/base/namespace.yaml` carries `metrics-scrape: true`, so a
  future adopted atuin is covered by construction.
- Atuin is not adopted live today (no namespace) — zero live impact.

Deviation recorded: worktree branched from main BEFORE this task file was
committed (Step 0 order inverted by human-driven flow). Task committed as
first work-unit on the branch instead; traceability preserved here.

Checks: L1+L2 on the touched kustomization (`kubectl kustomize` build +
kubeconform on the CNP file). Live proof is structural (above) — no live
atuin endpoint exists to probe.

Acceptance: rule 3 gone, `git diff` shows only its removal, commit
`refactor(atuin): drop redundant blackbox probe lane (covered by CCNP)`,
no push/PR/merge (human decides).
