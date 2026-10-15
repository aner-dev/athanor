# ODD Plan: Normalize Cilium short peer selectors to `k8s:` form (FINAL)

**Status:** DRAFT — execution NOT authorized by this file; needs explicit launch (see Launch gate).
**Route:** inline, single work-unit commit (mechanical prefix-only diff, 26 lines / 11 files — below any delegation threshold; if scope grows past it, stop and re-route).
**Authorized by:** user 2026-10-11 (plan draft ONLY).
**Launch gate (ALL must clear):** G1 active worktree `homelab.refine-cilium-clusterwide-policies` has committed or stashed its uncommitted `apps/forgejo/base/networking/cnp.yaml` change (SSH rule addition — same file this plan touches; normalize AFTER it lands to avoid a same-file collision); G2 executor sits on current `main` HEAD (rebase if branched — do NOT normalize inside `feat/headscale`, which lags `main` by 16 CNP files and inherits via rebase).
**TDD:** disabled (manifests). Verification = commands below, L1→L4 only (no live cluster needed — prefix normalization is admission-neutral: bare already matches via `any:` fallback, prefixed narrows to `k8s:` source with zero traffic change).
**Delivery strategy:** ONE work-unit commit. Conventional commit, no attribution, no push.
**Scope constraint:** add the `k8s:` source prefix to bare `io.kubernetes.pod.namespace:` short-form keys ONLY. Explicitly OUT: any semantic rule change (no ports, no entities, no CIDRs), long-form keys (already canonical `io.cilium.k8s.namespace.labels.*`), the retired `.labels.` variant (already rejected by check 4), live `kubectl`, secrets, `feat/headscale` branch edits.
**Reference:** ADR-061:21/37 (SHORT normative: `k8s:io.kubernetes.pod.namespace`, never bare); `docs/guides/namespace-label-contract.md` §3/§4/§6.4 (canonical short form); `scripts/check-namespaces.sh` check 4 (rejects long variant only — the gap N1 closes); `odd/tasks/cilium-policy-refining.md` :27 (acceptance gate: zero bare outside ADR dir), :44/:56 (parent debt class); commit `0fdeeac` (precedent: observability normalization); memory `architecture/cilium-selector-dual-standard-short-plus-long` (bare works via `any:` fallback — why nothing broke).

## Step 0 — verify inputs (do NOT skip; mismatch = STOP and reconcile, do not "fix forward")

1. Inventory still exact: `rg -n -P "^\s*\"?io\.kubernetes\.pod\.namespace" --glob '*cnp*.yaml' --glob '*ccnp*.yaml' apps infrastructure` (expected: 26 lines across exactly the 11 files in N2 — else STOP, debt moved).
2. Refine worktree clean on the shared file: `git -C /home/aner/workspaces/homelab.refine-cilium-clusterwide-policies status --porcelain -- apps/forgejo/base/networking/cnp.yaml` (expected: empty — else STOP, G1 open).
3. No semantic drift in scope files: `git log --oneline -3` on each N2 file shows no uncommitted/unreviewed rule changes pending (normalization must apply onto settled rules).

## N1 — close the verifier gap (`scripts/check-namespaces.sh`)

1. Add check 5 mirroring check 4's comment-stripping pattern: fail on bare short-form key `io.kubernetes.pod.namespace:` NOT preceded by `k8s:`, excluding `docs/adr/` (ADRs legitimately quote both forms) and full-line comments.
2. Prove it: run script BEFORE (passes — demonstrates the gap) then AFTER N2 plus a synthetic bare line (fails — demonstrates the guard). Record both outputs as evidence. No other script behavior changes.

## N2 — mechanical normalization (the 11 files, prefix only)

| File | Bare lines |
|------|-----------|
| `infrastructure/controllers/core/security/openbao/base/networking/cnp.yaml` | 6 |
| `infrastructure/controllers/core/system/flux-operator/base/networking/cnp.yaml` | 5 |
| `infrastructure/controllers/core/networking/cilium/base/networking/cnp.yaml` | 3 |
| `infrastructure/controllers/core/networking/cilium/base/networking/cnp-cilium-spire.yaml` | 3 |
| `apps/forgejo/base/networking/cnp.yaml` | 3 |
| `infrastructure/controllers/extended/system/keda/base/networking/cnp.yaml` | 1 |
| `infrastructure/controllers/extended/observability/node-exporter/base/networking/cnp.yaml` | 1 |
| `infrastructure/controllers/core/storage/longhorn/base/networking/cnp.yaml` | 1 |
| `infrastructure/controllers/core/security/external-secrets/base/networking/cnp.yaml` | 1 |
| `infrastructure/controllers/core/security/cert-manager/base/networking/cnp.yaml` | 1 |
| `apps/forgejo-runner/base/networking/cnp.yaml` | 1 |

1. Per line: `io.kubernetes.pod.namespace:` → `k8s:io.kubernetes.pod.namespace:`. Values, quoting, indentation untouched. `git diff` must show key-prefix changes ONLY — any other hunk = STOP, out of scope.
2. Verify L1→L4: `kustomize build` on every touched overlay + `kubeconform` strict; extended verifier (check 5) green.
3. Commit: `refactor(cilium): normalize short peer selectors to k8s: form`.

## N3 — close-out (REQUIRED, not optional)

1. Acceptance gate from `cilium-policy-refining.md` :27: `rg '(?<!k8s:)io\.kubernetes\.pod\.namespace' --glob '*.yaml' apps/ infrastructure/` returns zero outside `docs/adr/`. Record output.
2. Re-prove ADR-061's live proof: `apps/forgejo/base/networking/cnp.yaml` is now prefixed — either re-verify `forgejo-server-app-cnp` VALID live (L6, needs kubeconfig) or annotate the ADR's stale citation; never leave the citation pointing at bare bytes.
3. Tick the stale checkbox: `odd/tasks/fix-cluster-dns.md` T1 is already applied on `main` (`ccnp-coredns.yaml:91`) — mark it done with the commit reference instead of leaving `[ ]` behind fixed work.
4. Note in `cilium-policy-refining.md` (append-only touch, no rewrite): bare short-form debt CLOSED by this plan's commit hash.

## Acceptance (all checked with observed proof)

- [x] Step 0 inventory matched exactly (27/11, reconciled — plan table said 26/11, missed `flux-operator/cnp.yaml:89` endpointSelector line predating the draft; user authorized 27/11 on 2026-10-15) before any edit.
- [x] Diff is prefix-only (no semantic hunks) — `git diff` shows 27 `-`/`+` namespace-key pairs only, values/quoting/indent untouched.
- [x] Extended verifier green + gate `:27` rg returns zero outside ADRs — `check-namespaces.sh` PASS (checks 1–5 OK), gate rg exit 1 (zero hits), kubeconform strict 21/21 valid, L6 `forgejo-server-app-cnp` VALID live.
- [x] Single work-unit commit on the plan branch, unpushed (push/PR = user decision) — `refactor(cilium): normalize short peer selectors to k8s: form` on `fix/cnp-prefix-normalization`, no push (exact hash in execution report).

## Next step after N3

Prefix duality is CLOSED cluster-wide: one canonical short form, enforced by script, proven by gate. Remaining Cilium work (if any) continues under `cilium-policy-refining.md`, not here.
