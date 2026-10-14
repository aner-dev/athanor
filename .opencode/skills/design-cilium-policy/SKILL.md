---
name: design-cilium-policy
description: Design and author CiliumNetworkPolicy for a homelab workload. Use when adding network policy to a new or existing service, or when a workload's connectivity requirements change. Also use when reviewing an existing CNP for gaps or drift.
license: Apache-2.0
metadata:
  author: aner
  version: "0.0.1"
  status: experimental
  adr: ""
  tags: "cilium,network-policy"
---

# Cilium Policy Design Workflow

## Phase 0: Load cluster CCNP baseline (MANDATORY)

The agent MUST know the current cluster-wide policy state before designing any CNP.

**Primary source:** Run `kubectl get ccnp -A -o yaml` and read the output.

Summarize the active cluster-wide policies before proceeding. If this step is skipped, the resulting CNP may conflict with or duplicate existing CCNP rules.

## Phase 0.5: Offline fallback (CONDITIONAL — only if Phase 0 fails)

If and ONLY IF `kubectl get ccnp -A -o yaml` fails (cluster unreachable, kubeconfig missing, RBAC denied), then:

1. Read `references/ccnp-cached.yaml`
2. Explicitly warn the user: "Live CCNP baseline unavailable. Using cached snapshot from references/ccnp-cached.yaml, which may be stale."
3. Do NOT proceed silently. The user must acknowledge the staleness.

If the live command succeeds, skip this phase entirely.

## Phase 1: Analysis (MANDATORY — do not write YAML yet)

Load `references/analysis-checklist.md`. Produce a structured summary covering:

- Workload identity (namespace, labels, network-zone)
- Ingress sources (gateway, other workloads, health checks)
- Egress targets (DNS, databases, external APIs, toFQDNs)
- Ports and protocols for each flow
- Whether the workload needs CCNP-level baseline exemptions

Cross-reference this summary against the CCNP baseline from Phase 0. Flag any overlap or conflict.

Present this summary to the user before proceeding.

## Phase 2: Authoring

Only after Phase 1 is confirmed, load `references/cnp-schema.md` and author the policy.

Follow the Athanor naming conventions and label taxonomy. Do not invent new labels.

## Phase 3: Validation

Load `references/validation.md` and run the validation steps:

- `kubeconform` on the generated manifest
- `kubectl apply --dry-run=server` if cluster is reachable
- Confirm no CCNP duplication

Report the validation results explicitly.

- **Definition of Done:** a networking implementation is not done until the `net-probe` skill's live test battery runs green — load that skill before declaring completion.

## Phase 4: Review mode (CONDITIONAL — if the task is to review an existing CNP)

If the user's task is to review an existing policy rather than author a new one:

1. Run Phase 0 to load the live CCNP baseline.
2. Read the existing CNP being reviewed.
3. Run Phase 1 analysis against the existing CNP, treating it as the proposed design.
4. Identify gaps: missing egress, overly broad ingress, missing DNS, CCNP conflicts.
5. Present findings as a structured report. Do NOT modify the policy unless the user asks.
