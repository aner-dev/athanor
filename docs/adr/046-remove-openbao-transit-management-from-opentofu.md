# ADR-046: Removal of Secondary OpenBao Transit Unseal Architecture in Favor of Native Internal Storage

## Status
Accepted

## Context
During the initial deployment phase of the **athanor** homelab, OpenBao was configured with an external Transit Auto-Unseal pattern. This architecture relied on a secondary Vault/OpenBao instance (acting as a transit server) to store and manage the primary encryption keys required to unseal the main OpenBao cluster automatically upon boot.

Maintaining a secondary transit instance introduced several operational and structural pain points:
1. **Circular Dependency Risks:** Bootstrapping the main cluster required the secondary transit server to be active, healthy, and accessible before OpenBao could unseal itself.
2. **Infrastructure Complexity Overhead:** Managing dual OpenBao provider aliases (`vault` and `vault.transit_server`), dedicated transit policies, transit tokens, and cross-server authentication logic increased OpenTofu code bloat across both `base` and `production` environments.
3. **Resource Footprint on Single-Node Cluster:** Running an additional transit server workload on a single-node k3s environment consumed unnecessary compute resources without providing true high-availability benefit.

## Decision
Eliminate the secondary transit server dependency and refactor OpenTofu configurations to use native single-instance OpenBao unseal mechanisms:

1. **Remove Transit Provider Aliases:** Delete the `vault.transit_server` configuration alias from `base/versions.tf` and drop secondary provider instantiations from `production/providers.tf`.
2. **Purge Transit Unseal Resources:** Delete `base/transit_unseal.tf` entirely, removing all associated `vault_mount` (transit), key generation, dedicated transit policies, and token creation manifests.
3. **Streamline Module Signatures:** Remove `transit_openbao_addr` and `transit_root_token` input variables from both `base/variables.tf` and `production/variables.tf`, stripping their module arguments from `production/main.tf`.

## Rationale

| Target Dimension | Why it is relevant | Senior Audit Question |
| :--- | :--- | :--- |
| **Architectural Simplification** | Reduces the OpenTofu dependency graph and eliminates multi-provider setup overhead. | Why maintain two Vault provider definitions for a single-node homelab footprint? |
| **Bootstrapping Resilience** | Removes external API dependencies during the OpenBao startup sequence. | Can OpenBao recover from a full power-off state without querying an external transit endpoint? |
| **Codebase Maintainability** | Eliminates redundant secrets, tokens, and policy definitions from GitOps repositories. | Are we holding dead configuration code for features no longer running in production? |

### Detailed Explanation: Why External Transit Auto-Unseal Was Deprecated

While Transit Auto-Unseal is an enterprise pattern suitable for multi-cluster production environments, applying it to a single-node k3s homelab setup (`athanor`) added unwarranted operational debt:

* **Elimination of Multi-Provider Coupling:** The required use of `configuration_aliases = [vault.transit_server]` in `base/versions.tf` forced every caller of the `base` module to map two separate provider instances, complicating dry runs, local validations, and modular reuse.
* **Reduction of Blast Radius:** Storing root/transit tokens inside Kubernetes secrets (`kubernetes_secret`) to facilitate automatic cross-server unsealing exposed high-privilege credentials to the cluster state. Removing this pattern enforces better security hygiene.
* **Declarative Cleanliness:** OpenTofu module signatures are now explicit and lean, accepting only the attributes strictly necessary to configure engine paths, auth backends, PKI hierarchies, and application KV store populate loops.

## Consequences

### Positive
* **Cleaner OpenTofu Architecture:** Standardized on a single `vault` provider instance across all `base` and `production` modules.
* **Improved Local Operations:** Executing `tofu validate`, `tofu plan`, and `tofu apply` no longer requires secondary transit credentials or mock endpoints.
* **Lower Memory and CPU Footprint:** Reclaims resources by removing redundant transit container processes and helper controllers.

### Negative / Risks
* **Manual Unseal Operational Overhead:** Requiring manual unseal key entry (or native Shamir unseal workflows) following cold pod restarts or node reboots if automatic Shamir storage keys are not backed up securely out-of-band.
