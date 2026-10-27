# ADR-099: Persistent Rootful Podman Socket for K3D Validation

- **Status:** Proposed
- **Date:** 2026-10-27
- **Deciders:** Aner
- **Technical Domain:** Conventions / IaC
- **Supersedes:** Nothing (reverses TIL L14, which is a TIL finding, not an ADR)

## Context

OpenRC host without cgroup delegation; k3d entrypoint cgroupv2 helper +
kubelet need subcgroup creation (Hallazgo T3.4). L16/L32 were kubeconfig-guard
failures, not socket-persistence failures — category error to conflate. Per-run
human socket gate was the biggest speed friction for parallel agents/worktrees.

## Decision

Rootful Podman daemon as a persistently-INSTALLED unit on
`/run/podman-rootful/podman.sock` (`root:aner 0770`, `--time 0`, no TCP),
started manually per validation session (never per-loop, never enable-at-boot).
Daily driver stays rootless (Forgejo runners mount the user socket; moving CI
to rootful is explicitly rejected). Per-run human gate removed; authorization =
session/worktree grant + kubeconfig guard + single-writer convention.

Reference units (versioned artifacts, installed once by the human on the host,
never by the agent): `docs/k3d/podman-rootful-k3d.initd` (OpenRC, manual
`rc-service podman-rootful-k3d start/stop`, never added to a runlevel) and
`docs/k3d/podman-rootful-k3d.service` (systemd variant, manual `systemctl
start/stop`, never enabled). Privileged start/stop stays human-executed; the
agent never runs sudo (L25 doas finding stands).

## Threat model (single-user-uid)

Agents run as `aner` uid; a unix-socket rootful daemon = effective root for the
socket holder. On this single-user box the holder already owns the uid that can
`doas`, so marginal privilege added ≈ 0. Containment = socket path separation
(never default `DOCKER_HOST`), no TCP, trusted images only (prod pins: k3s
v1.34.5-k3s1, cilium 1.20.3), always-`down` (list-empty verify).

## Alternatives

- (a) persistent cgroup leaf delegation — least privilege, unverified here,
  fragile across boots.
- (b) custom entrypoint skipping helper — unsupported by k3d.
- (c) kind/direct k3s — same kubelet cgroup wall, no parity win.

## Consequences

Per-run gate friction gone; privileged start/stop stays human-executed;
revisit post-Arch/systemd-migration (native delegation may retire rootful —
decide on evidence of one green rootless loop).

## Related ADRs

- **Related:** [ADR-087](087-base-integrity-is-machine-verified.md)
  (branch integrity for the k3d slices landing this decision). No ADR is
  superseded: the reversed ephemeral-per-run recipe lives in TIL L14
  (`docs/til/k3d-agentic-harness-research.md`), not in an ADR.

## References

- ODD: `odd/tasks/k3d-instant-validation.md` (S3/S8, T4; Appendix A draft);
  `odd/tasks/k3d-agentic-testing-infrastructure.md` (T3.4 L14/L16/L25/L32).
- TIL: `docs/til/k3d-agentic-harness-research.md` (Hallazgo T3.4, ephemeral
  recipe this ADR persists + systemd variant source).
- Units: `docs/k3d/podman-rootful-k3d.initd`, `docs/k3d/podman-rootful-k3d.service`.
- Skills: `.agents/skills/k3d-local-dev/SKILL.md` (lane routing S4, S8 gate removal).
