---
name: internal-app-exposure
description: "Trigger: expose app internally, internal HTTPRoute, new internal route, Blocky DNS entry, internal-first exposure, CNP for new app. Wire internal-only exposure for a homelab workload: HTTPRoute, CNP, DNS, gates."
license: Apache-2.0
metadata:
  author: "aner"
  version: "0.1.0"
  status: experimental
  tags: "gateway,httproute,cilium,dns,blocky,onboarding"
---

# Internal App Exposure

## Activation Contract

Apply when exposing a workload on the INTERNAL gateway only (`.athanor.local`),
with its CNP and Blocky DNS entry. External routes are explicitly out of scope —
they need their own decision (TLS, OIDC, LB allocation).

## Hard Rules

- Internal-first only. No external hostname, no LB allocation in this skill.
- HTTPRoute mold: parentRefs internal gateway (kube-system), `PathPrefix /`,
  backend `<service>:<port>`. The internal gateway allows all routes, so no
  gateway label is needed — never invent labels (see `namespace-contract`).
- CNP via `design-cilium-policy`: ingress envoy → app port; egress = domain needs
  only. NEVER a per-workload DNS block (ADR-037 — inherited via
  `ccnp-global-dns-egress`). Selectors namespace-prefixed per ADR-040/061.
- One Blocky `customDNS` entry for the touched hostname only. Never reaudit
  Blocky here.
- **Three edits, not one.** A new route host also needs a row in
  `docs/conventions/identity-plane-coverage.md` (class + policy) and, when the
  row is `bypass`, the matching domain in `apps/authelia/base/helm-release.yaml`
  `access_control` — the wildcard answers `one_factor`, so a bypass row without
  its rule is drift. `tests/scripts/test-identity-plane-coverage.sh` proves both
  locally, and the PR gate fails **only in CI** if either is missing (measured
  2026-11-25: three route hosts cost a red gate on an otherwise green branch).
- **Activation is a fourth edit.** The workload's line in
  `apps/kustomization.yaml` is what makes Flux reconcile it; a route without that
  line renders nothing on the cluster.
- Namespace: reuse a suitable one when secret colocation demands it (Secrets do
  not mount cross-namespace); a genuinely new namespace goes through
  `namespace-contract`.

## Decision Gates

| Need | Action |
|---|---|
| External URL now | STOP — out of scope, needs TLS/OIDC/LB decision |
| UDP/STUN/DERP relay | STOP — relay phase, separate track |
| Workload probes | Owned by `app-template-workload`, not here |

## Execution Steps

1. Load the `namespace-contract` peer list, then hand CNP authoring to
   `design-cilium-policy`.
2. Author `route-http.yaml` (mold: `apps/headscale/base/networking/route-http.yaml`),
   `cnp.yaml` (same dir mold MINUS the DNS block), and the Blocky entry.
3. Verify: `kustomize build` + `kubeconform` 0 invalid on touched paths;
   `scripts/check-adr.sh` PASS; label verifiers PASS; `kube-linter` no NEW
   findings (transient `dangling-service` until Flux reconciles is known).
4. L6-lite (needs kubeconfig, never blind): reconcile → route resolves internally,
   CNP verdicts clean in hubble.

## Output Contract

Return the route/CNP/DNS diffs plus gate results. State internal-only scope and
the deferred external items explicitly.

## Promotion

Experimental: 2 instances (`headscale` phase C, `headplane` U2). Promote to stable
on the 3rd internal-app use; demote or merge into a sibling skill if still unused.

## References

- `apps/headscale/base/networking/route-http.yaml` + `cnp.yaml` — golden molds.
- ADR-064 §4 (internal-first), ADR-037 (no DNS block), ADR-040/061 (selectors),
  ADR-026 (gateway placement).
