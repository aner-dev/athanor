# ADR 040: Standardizing Double-Quoted Values in Cilium Network Policy Manifests

## Status

Accepted

## Context

During the audit and reconciliation of Cilium custom resource definitions—specifically `CiliumNetworkPolicy` (CNP) and `CiliumClusterwideNetworkPolicy` (CCNP) manifests—an inconsistency in YAML label value formatting was identified. String values inside `matchLabels` blocks and label filter lists were declared using a mixture of unquoted strings (`athanor.io/role: vault`) and double-quoted strings (`athanor.io/role: "vault"`).

Allowing unquoted values inside Kubernetes metadata and match selector blocks introduces structural and operational risks:

1. **YAML Parser Type Coercion:** YAML parsers automatically infer unquoted values such as `true`, `false`, `yes`, `no`, or numeric strings (`8200`, `9000`) as Boolean or Integer types rather than native Strings.
    
2. **Kubernetes API Specification Violations:** The Kubernetes API strictly requires label keys and values to be String primitives. Type coercion during parsing causes silent rule evaluation failures or schema validation rejections during Flux reconciliations.
    
3. **Regex and Line-Tool Ambiguity:** Inconsistent quoting impairs line-oriented text search tools (`ripgrep`) and structural processors (`yq`, `sd`) from reliably matching or updating label selectors across the codebase.
    

## Decision

Establish a mandatory formatting standard across all networking manifests (`cnp.yaml`, `ccnp-*.yaml`) within the **athanor** repository:

1. **Enforce Double-Quoting on Selectors:** All keys and values within `matchLabels`, `matchExpressions`, and Cilium filter specifications must be explicitly wrapped in double quotes (`"..."`).
    
2. **Automated Batch Processing:** Apply `yq` transformation rules across all current and future network policy manifests to re-encode scalar values under `matchLabels` into double-quoted string styles.
    
3. **Linter and IDE Enforcement:** Update repository documentation and syntax checking rules to fail validation when unquoted scalar strings are committed in `matchLabels` blocks.
    

## Rationale

|**Target Dimension**|**Why it is relevant**|**Senior Audit Question**|
|---|---|---|
|**Type Safety & Schema Integrity**|Prevents YAML parsers from converting numeric or boolean label values into non-string types.|Can a numeric port or boolean flag in `matchLabels` cause silent Cilium eBPF rule drops?|
|**Deterministic Automation**|Ensures `yq`, `sd`, and custom AST scripts can parse and mutate manifest selectors consistently.|Do our GitOps search and replace scripts handle both quoted and unquoted YAML entries predictably?|
|**GitOps Cleanliness**|Eliminates diff churn caused by different editors changing quoting styles back and forth.|Does the codebase enforce a single syntactic standard across all infrastructure layers?|

### Detailed Explanation: Mitigating YAML Type Coercion Hazards

YAML 1.2 specifications implement implicit type conversion for unquoted scalars. Leaving values unquoted in label selectors exposes infrastructure manifests to subtle runtime defects:

- **Boolean Coercion:** An unquoted label value like `athanor.io/enabled: true` is evaluated as a Boolean by standard YAML deserializers. When submitted to the Kubernetes API server, validation fails because `matchLabels` expects `map[string]string`.
    
- **Integer Coercion:** Numeric label values like `athanor.io/scrape-port: 9000` get parsed as integers, causing identity matching failures within the Cilium eBPF agent when evaluating string-based endpoints.
    
- **Special Character Protection:** Values or whitelist elements containing colons or wildcards (such as `"k8s:athanor.io/*"`) trigger YAML syntax errors if left unquoted due to key-value mapping ambiguities.
    

## Consequences

### Positive

- **100% Type-Safe Manifests:** Guaranteed string parsing across all Kubernetes API interactions and Cilium eBPF identity matches.
    
- **Clean AST Tooling Execution:** Standardized syntax enables deterministic modification of manifests via `yq` and `sd` without breaking document formatting.
    
- **Reduced Cognitive Load:** Removes formatting ambiguity during policy authoring and code reviews.
    

### Negative / Risks

- **Initial Repository Churn:** Executing a repository-wide batch conversion creates a one-time large diff across all network policy manifests in `apps/` and `infrastructure/`.

