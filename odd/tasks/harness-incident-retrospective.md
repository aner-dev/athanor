# Harness incident retrospective
Status: Active. Date: 2026-11-23 (last Status change).
Branch `docs/harness-incident-retrospective` based on `forgejo/main`.
Lane: L2-L3 local (docs, skills, AGENTS.md and conventions only; no cluster writes).
Risk: item 3 (AGENTS.md, skills and conventions are contracts other agents consume)

## Specs

- **S1** "Ok, dame un summary de quefixiaste. Así entendemos los issues y demás."
- **S2** "Quizá esto demande documentación y postmortem y doc steel."
- **S3** "E incluso un análisis del harness."
- **S4** "Hace eso, con toda esta información que tuviste. Hace un deep analysis."
- **S5** "Si hay que extender agentic skills, extender el agent's md o refinarlo."
- **S6** "Y las conventions del cluster y harness en general. Del home lab. Approaches. etcétera."

## Tasks

- T1 (S1-S2) — Author postmortem `docs/research/postmortem-2026-11-23-romm-restore-drill.md` with timeline, root causes, actions, observability gaps and declared unknowns; add `docs/research/INDEX.md` row. Route: parent inline. Status: done. Commit: `e98017f0`.
- T2 (S1-S2) — Author fixes SSOT `docs/research/2026-11-23-platform-and-gitops-fixes.md`: issue-to-fix-to-PR/evidence catalog (PRs 820/821/822/827/829/831/834/839), protected objects and explicit non-changes. Route: parent inline. Status: done. Commit: `e98017f0`.
- T3 (S3-S4) — Author harness deep analysis `docs/research/harness-analysis-2026-11-23.md`: ODD routing, delegation/verifier admission, context backstop, evidence budget, credential ceremonies, memory continuity, gate doctrines and concrete improvements. Route: parent inline. Status: done. Commit: `e98017f0`.
- T4 (S5) — Extend/refine agentic skills with measured lessons: Longhorn restore drill, Cilium identity-visible selectors, S3 egress proof, live incident gates; update `AGENTS.md` registration only where needed. Route: parent inline. Status: done. Commit: `e98017f0`.
- T5 (S6) — Refine cluster/harness conventions: storage lifecycle, Cilium selector/diagnosis, postmortem requirements, CI/gate caveats; keep ADRs untouched unless a new decision is required. Route: parent inline. Status: done. Commit: `e98017f0`.
- T6 (S1-S6) — Run scoped checks, independent verifier for Risk item 3, mirror feature state, push and open PR. Route: parent inline. Status: in progress. Commit: pending.

## Log

- L1 (user, verbatim, 2026-11-23): "Ok, dame un summary de quefixiaste. Así entendemos los issues y demás. Quizá esto demande documentación y postmortem y doc steel. E incluso un análisis del harness. Hace eso, con toda esta información que tuviste. Hace un deep analysis. Si hay que extender agentic skills, extender el agent's md o refinarlo. Y las conventions del cluster y harness en general. Del home lab. Approaches. etcétera."
- L2 (verification + fix, 2026-11-23): independent verifier admitted under Risk item 3 returned NO-GO for one change-caused factual contradiction: the postmortem said four protected `20261122` snapshots where raw evidence records two. Corrected to two. Reproduced `check-odd-plan` PASS 1/0, `check-til-index` PASS 177/177, `check-vocabulary` PASS 0 NEW, scoped `check-doc-links` PASS 9 files/0 findings, `diff --check` PASS, no secret literals, no ADR changed. Verifier confirmed all other S1-S6 evidence.
