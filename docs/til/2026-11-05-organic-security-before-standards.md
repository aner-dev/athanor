---
tags: [RSS]
---

# I converged on CIS/NSA controls before reading CIS/NSA

## Context

Through 2026-10/11 this homelab built its security posture by hand: fetching
best practices from the internet, rationalizing each one against a
single-node GitOps cluster, and keeping what survived contact with reality.
No CIS Benchmark, no NSA guidance had been opened at that point. The controls
that resulted (all committed on `forgejo/main`, checkpoint `c2445cad`):

- PSS `restricted`, non-root `USER 65532:65532`, read-only root FS, no
  `latest` without a digest pin nearby.
- One dedicated ServiceAccount per workload,
  `automountServiceAccountToken: false` where no API access is needed.
- CNP default-deny with `fromEntities` ingress + a 12-assert zero-trust
  smoke matrix run after every reconcile.
- Secrets by mechanism only: ESO + OpenBao contract, nothing in git, names
  in code and values in the runtime.
- Supply chain: digest-pinned image stages, short-SHA + `latest` tags with
  Flux Image-Automation pinning the digest, fail-closed registry login,
  never `--tls-verify=false`, private CA via trust-manager.
- Verification cadence: kube-linter SIGNAL on every PR, admin-run trivy
  config CLEAN + trivy image clean + kubescape NSA 100% on manifests before
  exposure changes, prowler deferred with accepted-design FAILs on record.

## Surprise

When the operator finally sat down to study the standardized guides (Nov
2026), the CIS Kubernetes Benchmark and the NSA hardening guidance turned
out to prescribe **the same controls** — least privilege, read-only/rootless,
network segmentation, image scanning, secrets off-cluster, policy
enforcement. Months of "unconscious" organic work had walked the same path
the standards pave. That convergence is the evidence this posture is
principled, not accidental — and it is worth recording BEFORE the guides
get wired in, because after adoption nobody can tell which controls were
earned and which were copied.

## Next time

- Checkpoint first: name the exact pre-adoption commit (`forgejo/main` here
  is `c2445cad6ee7279b8275064e1a0970f40035f846`, unchanged through this
  writing) so the "manual build" stays provable.
- Then adopt the guides as the normative layer on top (practice E,
  `odd/tasks/testing.md` L3): image-scan + manifest-policy gates
  pre-reconcile. Earned controls become enforced controls.
- Operator note (RSS seed): the story "I built it alone, the standards
  agreed with me" is only tellable once — this file is its receipt.

## Operator's words (RSS seed — personal, in your voice)

[ ] Fill this in by hand before publishing. Prompts: what did it feel like
to discover the guides prescribed your controls — vindication, suspicion that
you'd been reinventing, both? Which control cost the most to earn (name the
incident or the long night)? What would you tell someone starting their own
homelab tomorrow — adopt the guides on day one, or walk the manual path first
and why? One paragraph is enough; human rationale lives here, not in the
sections above.
