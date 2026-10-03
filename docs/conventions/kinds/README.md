# Per-kind file conventions

One file per Kubernetes kind with repo-specific file rules. Coverage grows on
demand — not every kind needs one.

## Index

- [helm-release.md](helm-release.md) + [helm-repository.md](helm-repository.md):
  Helm source/instance naming and storage declarations in `spec.values`.
- Networking kinds (CNP, CCNP, HTTPRoute naming and network zones) live at the
  conventions root for now: [cilium-network-policy-manifests.md](../cilium-network-policy-manifests.md),
  [cilium-clusterwide-network-policy-manifest.md](../cilium-clusterwide-network-policy-manifest.md).
  Migrate them here if that set grows past two files.
