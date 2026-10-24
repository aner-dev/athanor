---
name: k3d-local-dev
description: "Trigger: local k8s, local cluster, k3d, disposable validation cluster, pre-merge validation, local dev environment, cilium validate, flux local dev. Runs the disposable K3D local validation loop for pre-merge Kubernetes changes."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

## Activation Contract

Use when validating Kubernetes changes pre-merge against a disposable cluster (K3D) with Flux, Cilium and SOPS.

Do not use for production cluster work or one-off debugging.

## Hard Rules

- Never run a cluster lifecycle outside a disposable validation loop without human authorization.
- Work inside the assigned worktree; never use native `git worktree`.
- Base new slices from verified `forgejo/main`; stack parent-first via `--base=@`.

## Decision Gates

| Situation | Action |
| --- | --- |
| Cilium CNPs to validate | `cilium-dbg preflight validate-cnp`; `cilium connectivity test` |
| SOPS secrets to decrypt | `kubectl -n flux-system create secret generic sops-age --from-file=age.agekey=./age.agekey`; Kustomization `spec.decryption.secretRef.name: sops-age` |
| Flux source branch | test branch via GitRepository `ref.branch` |

## Execution Steps

1. Create K3D cluster (`k3d cluster create <name> ... --k3s-arg '--flannel-backend=none@server:*' --k3s-arg '--disable-network-policy@server:*'`).
2. Bootstrap Flux from the test branch (`flux bootstrap git --branch=<test>` or GitRepository ref).
3. Apply and validate: `cilium status --wait`, `cilium-dbg preflight validate-cnp`, `cilium connectivity test`, `flux check --pre`.
4. Destroy (`k3d cluster delete <name>`).

## Output Contract

Return: cluster name, branch validated, gate results, teardown status.

## References

- `docs/til/k3d-agentic-harness-research.md`
- `docs/conventions/worktrunk-standard.md`
