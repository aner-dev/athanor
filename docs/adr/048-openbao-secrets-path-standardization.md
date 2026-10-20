# ADR-048: Kubernetes Namespace Isolation Standard for OpenBao KVv2 Paths

## Status
Superseded by ADR-088 (Secret payload contract)

## Context
When securing workloads in the `athanor` cluster using OpenBao and External Secrets Operator (ESO), access controls relies on granular read-only policies mapped to Kubernetes ServiceAccount tokens. 

Previously, secret paths inside the OpenBao KVv2 engine lacked a consistent hierarchy, using fragmented prefixes such as `homelab/<app>`, `flux/<app>`, `apps/<app>/production`, and `athanor/<secret>`. This structural drift required manual policy definitions per workload in OpenTofu and elevated the risk of overly permissive wildcard paths (e.g., `secret/data/apps/*`), which violates the principle of least privilege.

## Decision
I adopt **`secret/data/k8s/<namespace>/...`** as the mandatory structural standard for all Kubernetes workload secrets in OpenBao.

1. **Deterministic OpenTofu Generator Standard:**
   The `workloads_roles.tf` dynamic generator enforces this fallback pattern across all workloads:
   ```hcl
    secret_path = lookup(config, "secret_path", "secret/data/k8s/${lookup(config, "namespace", name)}/*")
    ```

## Related ADRs

- **Superseded by:** [ADR-088](088-secret-payload-contract.md) (Secret payload
  contract). The mount-relative `k8s/<namespace>/<app>[/<component>]` spelling is
  now the canonical form for both `remoteRef.key` and the storage hierarchy;
  `secret/data/...` is reserved for policies and commands.
- **Related:** [ADR-018](018-standardized-naming-convention-for-external-secrets-kinds.md),
  [ADR-035](035-rustfs-s3-credentials-kvv2-path-standardization.md).
