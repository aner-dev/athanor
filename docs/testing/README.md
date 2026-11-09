# Testing doctrine

Decoupled home for how athanor proves things. Predecessor and still-normative
for the layer model: [testing-and-validation.md](../guides/testing-and-validation.md).

| File | One line |
|---|---|
| [principles.md](principles.md) | Testing is a requirement, not an improvement; gate/signal/planned vocabulary; validation vs testing. |
| [validation.md](validation.md) | Pre-reconcile gates L1–L4, as-is: yamllint, kustomize, kubeconform, kube-linter signal. |
| [disposable-k3d.md](disposable-k3d.md) | Disposable k3d lanes: instant for apps, disposable-full for CNP/network/Flux-structure. |
| [post-reconcile.md](post-reconcile.md) | Post-reconcile behavior: zero-trust smoke matrix, L6 observability rows, Longhorn smoke. |
| [continuous.md](continuous.md) | Workstation-cron watchers: report-only, out-of-cluster witnesses. |
| [security-cadence.md](security-cadence.md) | Security cadence: trivy/kubescape/prowler evidence, OWASP mapping, revisit triggers. See also [website-exposure.md ## Cadence](../conventions/website-exposure.md) for the decided pre-exposure cadence. |
| [cncf-events.md](cncf-events.md) | External event standards: CloudEvents/CDEvents status, SIG-Interop archived, adoption level (reference only — not local terms). |
