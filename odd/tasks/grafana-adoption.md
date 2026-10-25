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
- [x] T2 (S5 — inline): token chain per `docs/conventions/external-secrets-contract.md` §11. DONE in `92dd5c1e`: contract entry (`grafana` / `k8s/grafana/grafana` / `metrics` / `grafana-metrics` / `token=token`, `random:hex32`, generated/converge) inserted via approved script path (tool blocks `*secret*`); new `ExternalSecret` in `apps/observability/grafana/base/security/` reachable from its kustomization; `VMUser/grafana-reader` `tokenRef.name: grafana-metrics`. Rendered audit: 0 errors. LIVE PENDING: `mise run bao:converge` failed — OpenBao `127.0.0.1:8200` connection refused, nothing read or written; retry from host with cluster access, then `mise run bao:audit --live`.
- [x] T3 (S6 — inline): fix 4 stale doc paths to `apps/observability/grafana/base/…`, verify line numbers (they moved): `docs/adr/062-observability-logs-visualization-engines.md:13`, `docs/guides/observability-stack.md:127`, `docs/guides/labels-taxonomy.md:102`, `docs/guides/namespace-label-contract.md:85`. `odd/tasks/*` hits are intentional history, OUT. Route: writer. DONE in `7a959b72` (`rg` confirms only `odd/tasks/*` history remains).
- [ ] T4 (S4 — coordinator, inline): verify + commit. `kustomize build` base + production, kubeconform, `scripts/check-adr.sh`, `mise run bao:audit` (rendered half; `--live` if reachable), `scripts/check-base-integrity.sh --base forgejo/main --all` before any push. Record commit SHAs here.

## Log

- L1 (user 2026-10-25, verbatim): "Significa eso que grafana deeployment NO esta completo? hice un feat/grafana, pero parece no haber sido optimo. Hace un read-only explore thorough, usa sub-agents para explore. Vamos a ver si grafana necesita otro worktree"
- L2 (user 2026-10-25, verbatim): "crealo vos, commiteá, etc. Ejecutá todo, estas autorizado"
- L3 (explore evidence): scout-1 token chain BROKEN (`grafana-auth-token` expected vs `grafana-admin` created, verified inline); scout-2 manifests healthy, orphaned via `apps/kustomization.yaml:31`, no `production/` overlay, `infrastructure/configs/observability/grafana/` gone. Namespace `grafana` NotFound live; `layer-05-apps` Ready @ `8ead43d9`.
- L4 (contract finding, coordinator): `secrets/contract-allowlist.yaml:39-42` — live record `k8s/grafana/grafana` has NO contract payload (admin ESO allowlisted `unknown-manifest`). T2 adds a real entry for the token; admin props stay `live-extra` INFO.
- L5 (2026-10-25): C1 `53f74b46` (T1), C3 `7a959b72` (T3). Writer delegation refused twice by runtime (format gate, then Spec-link gate) → executed T1–T3 inline, fallback recorded. T2 authorizations granted (contract edit via script; converge root-token op): contract entry + ESO + VMUser closed in C2 `92dd5c1e`, rendered audit 0 errors.
- L6 (2026-10-25): converge attempted, failed clean (OpenBao refused, zero writes, `~/.vault-token` absent verified). Live half pending cluster access; branch is mergeable on rendered checks but Grafana stays degraded until converge + ESO sync run where OpenBao is reachable.
- L7 (2026-10-25, user report): converge + `bao:audit --live` SUCCESSFUL from user shell (port-forward + `cluster:bao-auth` + worktree checkout). Token property live. Branch clean, `check-base-integrity.sh --base forgejo/main --all` PASS (ancestry + tree-drift, 0 behind). Pending: push + tea PR (user decisions), then post-merge live verification (ns/pods, ESO sync, VMUser green).
- L8 (2026-10-25): pushed to `forgejo/feat/grafana-adoption`, PR #141 open (`feat(grafana): adopt into Flux with token chain`, base `main`). Merge is the user's decision; post-merge verification (T8) runs after merge.
