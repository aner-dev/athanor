# ODD Adoption: Grafana into Flux + token chain + stale docs

**Branch:** `feat/grafana-adoption` — worktree `~/workspaces/homelab.feat-grafana-adoption`, base `forgejo/main@8ead43d9` (verified: local `@{u}` == remote, fetch clean).
**Route:** delegated writer (`gentle-ai-worker`); writer trigger fired (4+ non-trivial files across manifests + contract + docs). Coordinator commits, verifies, synthesizes. Scouts already returned file:line evidence ( explore phase, read-only).
**Authorized by:** user 2026-10-25 ("crealo vos, commiteá, etc. Ejecutá todo, estas autorizado"). Commits on this branch authorized; push/PR/merge stay user decisions per repo policy.
**TDD:** disabled (manifests). Verification = kustomize build + kubeconform + check-adr.sh + bao:audit (rendered; live half if reachable) + check-base-integrity.sh before any push.
**Delivery:** 4 work-unit commits (C0 task doc, C1 adoption, C2 token chain, C3 docs). Conventional commits, no attribution.

## Specs

- S1: "Significa eso que grafana deeployment NO esta completo?" — verdict YES: `kubectl get ns grafana` → NotFound; manifests present-but-dead, never wired into Flux.
- S2: "hice un feat/grafana, pero parece no haber sido optimo" — finding: PR #4 (`aa968f52`, commits `0cfb30d3`/`71594171`/`f0d41f1d` + `cc9956ff`) merged backbone to main; adoption (overlay + uncomment + token) never happened. No live branch/worktree remains.
- S3: "Vamos a ver si grafana necesita otro worktree" — decision YES: adoption crosses manifests + secrets contract + docs; owns its worktree (this one).
- S4: "crealo vos, commiteá, etc. Ejecutá todo, estas autorizado" — scope: implement T1–T3, verify, commit on this branch. Push/PR/merge NOT included.
- S5 (from grafana-token-followup.md:20): "G1 create the ESO ExternalSecret (or equivalent) producing `grafana-auth-token` with the VMUser credential, verify the object leaves degraded state".
- S6 (from grafana-token-followup.md:26): "`rg infrastructure/configs/observability/grafana/` returns zero hits (excluding history/TILs)".

## Tasks

- [x] T1 (S1,S2,S3 — writer-fallback inline): create `apps/observability/grafana/production/kustomization.yaml` as passthrough (`resources: [../base]`, ntfy mold) + uncomment `apps/kustomization.yaml:31`. Route: writer, evidence `apps/observability/ntfy/production/kustomization.yaml:5`. DONE in `53f74b46` (kustomize build base+prod exit 0, validate-kubeconform.sh PASS 20/20).
- [ ] T2 (S5 — inline, BLOCKED on two gated items, see L5): token chain per `docs/conventions/external-secrets-contract.md` §11. DONE (uncommitted): `apps/observability/grafana/base/security/vmuser-token-secret.yaml` (ESO `grafana-metrics` → Secret key `token`), security kustomization entry, `VMUser/grafana-reader` `tokenRef.name: grafana-metrics`. Renders in prod build. PENDING: contract entry in `secrets/contract.yaml` + `mise run bao:converge`. Audit rendered half honestly red: `ERROR unknown-manifest: grafana/grafana-metrics`.
- [x] T3 (S6 — inline): fix 4 stale doc paths to `apps/observability/grafana/base/…`, verify line numbers (they moved): `docs/adr/062-observability-logs-visualization-engines.md:13`, `docs/guides/observability-stack.md:127`, `docs/guides/labels-taxonomy.md:102`, `docs/guides/namespace-label-contract.md:85`. `odd/tasks/*` hits are intentional history, OUT. Route: writer. DONE in `7a959b72` (`rg` confirms only `odd/tasks/*` history remains).
- [ ] T4 (S4 — coordinator, inline): verify + commit. `kustomize build` base + production, kubeconform, `scripts/check-adr.sh`, `mise run bao:audit` (rendered half; `--live` if reachable), `scripts/check-base-integrity.sh --base forgejo/main --all` before any push. Record commit SHAs here.

## Log

- L1 (user 2026-10-25, verbatim): "Significa eso que grafana deeployment NO esta completo? hice un feat/grafana, pero parece no haber sido optimo. Hace un read-only explore thorough, usa sub-agents para explore. Vamos a ver si grafana necesita otro worktree"
- L2 (user 2026-10-25, verbatim): "crealo vos, commiteá, etc. Ejecutá todo, estas autorizado"
- L3 (explore evidence): scout-1 token chain BROKEN (`grafana-auth-token` expected vs `grafana-admin` created, verified inline); scout-2 manifests healthy, orphaned via `apps/kustomization.yaml:31`, no `production/` overlay, `infrastructure/configs/observability/grafana/` gone. Namespace `grafana` NotFound live; `layer-05-apps` Ready @ `8ead43d9`.
- L4 (contract finding, coordinator): `secrets/contract-allowlist.yaml:39-42` — live record `k8s/grafana/grafana` has NO contract payload (admin ESO allowlisted `unknown-manifest`). T2 adds a real entry for the token; admin props stay `live-extra` INFO.
- L5 (2026-10-25): C1 `53f74b46` (T1), C3 `7a959b72` (T3). Writer delegation refused twice by runtime (format gate, then Spec-link gate) → executed T1–T3 inline, fallback recorded. T2 BLOCKED on: (a) edit of `secrets/contract.yaml` — read/edit tool blocks `*secret*` paths, needs user-approved safer plan; (b) `mise run bao:converge` — needs specific root-token authorization per AGENTS.md/bao skill (`secret-tool` fetch). T2-partial (ESO+VMUser, uncommitted) will join C2 with the contract entry once authorized.
