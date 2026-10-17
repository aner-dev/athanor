# ODD (evaluative): Tetragon pilot — runtime security observability

**Route:** direct inline (subagent runtime unavailable; read-only evaluation, NO cluster mutation).
**Authorized by:** user 2026-10-15 (evaluate only — deploy needs a second explicit authorization).
**PILOT AUTHORIZED 2026-10-15** with the scope above. Pre-checks before any manifest:
BTF presence (user-shell, privileged host read) + namespace decision (open question).

## Pre-checks resolved 2026-10-15

- **BTF: OK** (verified live via `kubectl debug node`, twice).
- **Namespace: `kube-system` (DECIDED, standard to document).** Rationale:
  unanimous upstream default (every official command uses `-n kube-system`,
  getting-started assumes single-node); a hostNetwork+privileged DaemonSet
  gains no real isolation from its own namespace (theater); avoids full
  namespace-contract onboarding for an agent that watches everything;
  co-locates with cilium/local-path under known CNP patterns; default
  exportDenyList already excludes kube-system from file export (no
  self-observation loop — agent health via `:2112` metrics, not its own log).
**Hardware budget (verified live 2026-10-15):** 12T Ryzen 5600GT / 27 GiB usable / NVMe.
Live headroom: 16% CPU, 49% MEM (~10 cores + ~14 GiB free). BTF presence UNVERIFIED
(user check below) — hard requirement for Tetragon on this Artix kernel 7.1.9.

## What Tetragon is (upstream facts, tetragon.io + helm chart v1.7.1)

- eBPF runtime observability + enforcement: process exec/exit ancestry, file
  access, capabilities, kprobes, network-connect events WITH process context
  (binary + parent — the loop Hubble cannot close: Hubble shows FLOWS,
  Tetragon shows WHO).
- Deploy: Helm `cilium/tetragon`, DaemonSet, **hostNetwork: true REQUIRED**
  for process visibility (CNP design consequence: host-network pods don't take
  pod-identity policy the same way — needs entity/host treatment, not a plain
  endpointSelector CNP).
- Defaults that matter: agent `resources: {}` UNBOUNDED (must pin);
  file export `tetragon.log` 10 MB × 5; exportDenyList excludes kube-system
  from FILE export (not gRPC); `enableK8sAPI: true` (needs API egress
  443+6443 — our new standard applies); metrics `:2112`; `tetra` CLI for ad-hoc.
- Kernel gate: needs BTF (`/sys/kernel/btb/vmlinux`); FAQ covers missing-BTF.

## ROI vs this homelab

- Functionality gained: process-ancestry answers ("who spawned it?"), file
  integrity, capabilities audit, cred-change kprobes, connect events with
  binary attribution, optional enforcement later. Fills the SECURITY axis the
  hiring story lacks (network story is Hubble-covered).
- Cost: DaemonSet agent (~100-300m + low-hundreds MiB typical on quiet
  homelab — must pin requests/limits, defaults unbounded) + operator
  (10m/64Mi tiny) + export volume + one more privileged DaemonSet to maintain.
  Headroom says YES with margin.
- Overlap check: Hubble (flows) — complementary, not duplicate. Kubeshark
  (L7 payloads) — stays ephemeral. Inspektor Gadget (ad-hoc) — stays CLI.

## Pilot scope (proposed, NOT authorized)

1. User pre-checks (shell): BTF present; `helm repo add cilium`.
2. Namespace decision per contract (NOT kube-system default blindly — evaluate
   `tetragon` ns vs kube-system + ccnp-infra-controllers membership).
3. HelmRelease via helmrelease-baseline skill (repo-pinned source, values:
   pinned resources, export rate-limit, metrics scrape-target label).
4. CNP for agent API egress + metrics ingress; hostNetwork entity treatment.
5. 2 sample TracingPolicies (exec ancestry + capabilities audit), export to
   stdout, verify with `tetra getevents`.
6. Acceptance: 72h quiet (no CPU/mem alarms), 1 drill (rogue exec detected with
   full ancestry), docs entry in hiring Door 1.

## Related verdicts (same session)

- Kubeshark: EPHEMERAL ONLY (`tap` during debug, never committed) — own docs
  admit per-node production CPU for real-time indexing; duplicates Hubble.
- Inspektor Gadget: stays CLI on user machine (`krew install gadget`,
  temporary `kubectl gadget deploy` / `undeploy`) — zero repo artifacts.
  NOT activatable from sandbox (no binary here; cluster deploy is user-shell).

## Recovery

Nothing applied — nothing to revert. Decision gate below is the only outcome.
