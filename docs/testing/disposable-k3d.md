# Disposable k3d validation

Per `.agents/skills/k3d-local-dev/SKILL.md`. Two Flux control planes, never
crossing: prod Flux reconciles `forgejo/main` only; each validation cluster
runs its own ephemeral Flux reconciling the slice branch.

## Lanes

| Lane | For | Shape |
|---|---|---|
| instant | app manifests | bare k3s + flannel default, no Cilium, no Flux bootstrap; `kubectl apply --dry-run=server` + `kubeconform -strict -summary` + smoke probe |
| disposable-full (S6) | CNP / network / Flux-structure | k3d + Cilium 1.20.3 + Flux bootstrapped from the slice branch; reconcile, never manual apply |

Coordinator classifies per diff and records `lane:` in the feature doc.
Docs/values-only changes need no cluster (L2–L3 local). Live cluster is
post-merge single-writer only.

## Decision gates inside disposable-full

- `cilium-dbg preflight validate-cnp` = **GATE**, must be green.
- `cilium connectivity test` full suite = **INFORMATIONAL**, never a gate.
  Two known platform failures do not fail the lane:
  `no-policies/pod-to-hostport` (exit 7) and
  `allow-all/except-world/pod-to-service` (timeout); upstreams
  `cilium/cilium#41979` and `cilium-cli#399`.

## What k3d never proves

- **Main-only state**: Gateway listeners materialised from `main`.
- **Prod-only state**: DNS/tunnel, S3, Longhorn data, single-node limits.

That is the post-merge third moment, not a fix round.
