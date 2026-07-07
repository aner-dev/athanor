# TODO 
- [ ] observability (0%)
- [ ] networking
- 
# `cnpg-operator`
- the `cnpg-operator` applies a lot of labels to the resource it creates & manages by default 
  - check the `cnpg operator docs page` to see them.

## HelmRelease `values` section (pending).
| Configuration Key | Default | Recommended Homelab Value | Rationale |
| :--- | :--- | :--- | :--- |
| `priorityClassName` | `""` | `"homelab-critical-infra"` | Prevents your database orchestration engine from being evicted if your single node experiences severe resource pressure. |
| `crds.create` | `true` | `true` (Explicit) | Keeps CRD management bound inside the Helm lifecycle. This is perfectly safe for CNPG since their upgrades are fully backwards compatible. |
