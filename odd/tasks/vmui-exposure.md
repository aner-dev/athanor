# vmui-exposure — expose embedded vmui via internal gateway (ADR-105 §Decision-2)

Follow-up slice of ADR-105: add the internal-only `HTTPRoute` to VMSingle `:8428` (vmui) plus the matching CNP ingress lane. No new pod/image/storage/secret; docs-only plane otherwise untouched.

Branch `feat/vmui-exposure` from `forgejo/main` `1166d798`. Delivery: `single-pr`. Test runner: kustomize render + kubeconform (manifest scope) + `check-base-integrity.sh`; no cluster runner (no live writes from this slice).

## Specs (decisions pre-made — execute, don't re-litigate)

- **S1** HTTPRoute on the internal gateway → `vmsingle-athanor-metrics-db.victoriametrics:8428`. Internal-only: `parentRefs` internal-gateway (`kube-system`, `sectionName: websecure`), hostname under `.athanor.local` per ADR-105 (reconcile with ADR-026/027 and the `hubble.athanor.local` / `grafana.homelab.local` precedents — record the chosen hostname with reason). Home: `infrastructure/controllers/extended/observability/victoriametrics/base/networking/` + its kustomization reference. Mold: `apps/observability/grafana/base/networking/route-http.yaml`, `infrastructure/controllers/core/networking/cilium/base/networking/route-http-hubble-ui.yaml`.
- **S2** CNP ingress lane for gateway traffic: `fromEntities: [ingress]` (NOT `fromEndpoints: {cilium-envoy}` — envoy runs hostNetwork with no endpoint identity, never matches; grafana-cnp rule 1, T6 live-proven 2026-10-30) to container ports `8428`+`8429`/TCP (vmsingle Service `:8428` aliases `targetPort 8429`, container listens `8429` only per live pod spec 2026-10-30; Cilium matches `toPorts` POST-NAT — same comment block on the cnp-victoriametrics-pipeline grafana lane; source-half mirror is grafana-cnp rule 2). Additive only — existing lanes untouched. Home: same `networking/` dir (`cnp.yaml`, policy `cnp-victoriametrics-pipeline`).
- **S3** Gates (all observed, not claimed): `kustomize build` renders the touched kustomization(s) clean; kubeconform clean on rendered/new manifests; `scripts/check-base-integrity.sh --base forgejo/main --all` PASS. No `flux diff`/L6 (no kubeconfig in this slice). `Risk: none` — additive route + allow-lane, internal-only, precedent-covered (grafana `:8428` lane exists); no secrets, no data-plane writes.
- **S4** Delivery: single work-unit commit `feat(observability): ...` on this branch (branch type `feat/` → commit type `feat`, label `type:feature`); push/PR/merge stay user-gated, never from the execution session.
- **S5** ADR-106 refines ADR-105 §Decision-2 (lane shape only, related-only, no supersession — precedent ADR-060; 105 stays `Accepted`); INDEX row added atomically; gates re-run. `Risk: none` — docs-only.

## Tasks

- T1 [x] S4 — Task doc (this file) + Engram mirror `odd/vmui-exposure/tasks` before first source write. Route: inline (parent).
- T2 [x] S1,S2,S3 — Worker (`gentle-ai-worker` mvwdsn3r-1-du1a): route `vmui-http` (26 lines, `vmui.athanor.local`), CNP lane `fromEntities [ingress]` → `8428`+`8429` (+17), kustomization ref (+1); gates green (render OK, kubeconform 3/3, base-integrity PASS). Parent re-ran all gates: green. Route: delegated. (L4)
- T3 [x] S4 — Parent: verified worker evidence (gates re-run green), work-unit commit (identity in mirror + session report); report. Push/PR user-gated. Route: inline (parent).
- T4 [x] S5 — ADR-106 + INDEX row + gates + commit (identity in mirror + session report). Route: inline (parent).
- T5 [ ] Post-merge live verify (owner: user-side — no kubeconfig in slice, route not live until merge+reconcile): `curl -k https://vmui.athanor.local/` expect 200; on green, add URL to `guides/hardware-inventory.md` transport inventory. Route: n/a (human).

## Log

- L1 (user, verbatim, 2026-10-31): "crea el ODD de ese follow up y en un worktree 'wts -c' (autorizado) y ejecutalo ahora con un gentle-ai worker"
- L2 (decision, 2026-10-31): scope locked to S1+S2 (route + CNP lane); `wts -c` resolves to `wt switch --create` (`wts` does not exist; worktrunk `wt` 0.80.0 is the only manager). Branch `feat/vmui-exposure` (new capability → `feat/`; slug 13 chars) from `forgejo/main` `1166d798`; branch private (new, unpushed) per update-strategy rule 4. Worker executes, parent commits (worker contract: no commits).
- L3 (correction, 2026-10-31): S2 rewritten before execution — inline reads proved the envoy-endpoints design dead on arrival (grafana-cnp rule 1, T6 live 2026-10-30: gateway traffic arrives as reserved `ingress` identity) and the `:8428`-only port wrong (cnp grafana-lane comment: Service `:8428` aliases `targetPort 8429`, container listens 8429 only). Lane is now `fromEntities: [ingress]` → `8428`+`8429`. Routine correction, no scope change.
- L4 (evidence, 2026-10-31): worker mvwdsn3r-1-du1a completed (S1/S2/S3 PASS, `Risk: none`, no commits per contract); parent verified diff (+18/-0) and re-ran gates green. Commit identity in Engram mirror + session report.
- L5 (correction, 2026-10-31): parent's review synthesis wrongly claimed `:443` globally 403 (based on F1-verdict/F3 state @ 2026-10-17). Superseding evidence: `odd/tasks/fix-gateway-403.md` F4 (2026-10-27) flipped the scheme — `:443` green, `:9443` lane retired for forgejo — and the user live-confirmed grafana + forgejo UIs loading on `https://*.athanor.local` on 2026-10-31. Consequence: the vmui `:443` route is expected to WORK like grafana's (not "broken-harmless"); no TCP-bypass needed. The `Risk: none` + merge verdict stand (neither depended on the 403 claim).
- L6 (evidence, 2026-10-31): ADR-106 (related-only refinement, precedent ADR-060) + INDEX row; `check-adr.sh --base forgejo/main` PASS 7/7 (104 files, 103 rows); render + kubeconform + base-integrity green. T5 stays user-side post-merge.
- L7 (evidence, 2026-10-31): user authorized push+PR; pushed `feat/vmui-exposure` to `forgejo`; PR #235 `https://forgejo.athanor.local/forgejo_admin/athanor/pulls/235` (label `type:feature`). Merge pending user order (independent review already PASS pre-PR).
