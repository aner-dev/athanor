# FOSS agent-sandbox with checkpoint-move (PARKED)

Tags: cloud-security, devsecops, side-project, parked, src-lane-candidate, agent-isolation
Status: PARKED — do not work on this. No action before: gateway stall closed
AND Arch migration done AND explicit user unpark order.
Revisit triggers: career move toward DevSecOps/agent-infra; `sbx` pricing or
account policy pain personally felt; one free month with no homelab fires.

## One line

A Linux-only, self-hosted, no-account FOSS answer to `sbx move`: checkpoint a
local agent microVM and resume it on your own VPS over your own tailnet.

## Why it could matter (kept, not pursued)

- The gap is real and scoped: local microVM (Firecracker/QEMU) + private
  engine (containerd) + snapshot (savevm/CRIU/zfs-send) + remote (VPS +
  headscale) all exist; the unified checkpoint-move UX with credential
  re-injection does not (Daytona self-hosted and E2B-open cover adjacent,
  account/cloud-shaped ground).
- Career signal: agent isolation + DevSecOps is the hottest hiring surface in
  infra; a live, dogfooded tool beats a certificate.
- It fits this repo's `src/` first-party lane (ADR-074) if it ever starts.

## Scope lock (if ever unparked — non-negotiable)

- Linux-only. No macOS/Windows VMM (that is Docker's moat, not ours).
- Self-hosted-first, no accounts, no billing, no multi-tenancy, no org
  governance. Those four are a company, not a project.
- Credential model: secrets never enter the guest (proxy at boundary, sbx
  got this right — copy the property, not the product).

## Validation gate (the only metric that matters)

MVP (scripts + docs moving YOUR sandbox laptop↔VPS) → use daily for one
month → continue iff used; else re-park, no sunk-cost ceremony.

## Non-goals (explicit, to prevent scope creep on unpark)

Full `sbx` parity, metered cloud, metered anything, SaaS, supporting other
users' infra, Windows/macOS, TEE/confidential-computing editions.

## Related

- `docs/guides/virtualization-security.md` (§A parity analysis — the "why
  this gap exists" rationale).
- `docs/guides/future-improvements/kata-containers-isolation.md` (why Kata is
  not the vehicle).
- Engram mirror: topic `sideproject/foss-sandbox-move`.
