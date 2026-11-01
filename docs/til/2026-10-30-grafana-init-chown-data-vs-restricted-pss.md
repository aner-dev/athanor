# Enabling persistence can break PodSecurity — check the chart's init containers

## Context

Grafana namespace enforces PSS `restricted:latest` (in `namespace.yaml`
since day one). Grafana ran fine for months with `persistence.enabled:
false`. The moment persistence was enabled (sqlite on Longhorn), the
rollout stalled: `ReplicaSet … FailedCreate — violates PodSecurity
"restricted:latest"` on the chart's `init-chown-data` container, and the
old pod had already scaled to zero — Grafana down, PVC stuck Pending
(WFFC, a red herring).

## Surprise

The violator was not the main container (the chart ships
restricted-compatible `containerSecurityContext` + pod-level
`runAsNonRoot/fsGroup`). It was `init-chown-data`, which runs
`chown -R 472:472` and therefore *must* run as root with CAP_CHOWN —
something no `securityContext` override can square with `restricted`.
Any chart gate of the form "needs root to prepare the volume" is
structurally incompatible with an enforcing namespace; the fix is not a
tighter context but removing the need: here `initChownData.enabled:
false`, because pod-level `fsGroup: 472` makes kubelet chown the fresh
volume on first mount anyway.

## Next time

When flipping `persistence.enabled` (or any value that adds init
containers) in a PSS-restricted namespace:

1. Render the chart and list **every** init container, not just the app
   one: `helm template … --show-only templates/deployment.yaml |
   grep 'name: '`.
2. For each, check effective (pod-merged) policy: pod-level
   `runAsNonRoot/fsGroup/seccomp` covers containers that don't override;
   anything requiring root/CAP_* (chown, sysctl, iptables) fails closed.
3. Prefer chart kill-switches (`initChownData.enabled: false`) over
   context surgery when a kernel-level mechanism (fsGroup, volume
   ownership) already covers the need — and say which mechanism in the
   comment, so the next reader doesn't "fix" it back on.
4. Don't chase a Pending WFFC PVC while no pod can schedule — fix the
   scheduler blocker first; the bind follows.
