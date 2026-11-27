# ADR-112: Scoped Agent Debug Capability (Read-Only Doas Wrapper + Ephemeral Privileged Debug Pod)

- **Status:** Proposed
- **Date:** 2026-11-05
- **Deciders:** Aner
- **Technical Domain:** Node Operations, Security (least privilege), Agentic Operations

## Context

The 2026-11-02 gateway-Envoy to pod upstream stall diagnosis took roughly 20
human-executed batches because the agent shell has no tty: `doas` always
prompts, background `doas` is impossible (SIGTTOU/SIGTTIN, no tty ticket), and
the Cilium image ships no net-debug tooling. The standing doctrine in the
`k3d-local-dev` skill — "agent never runs sudo", privileged `rc-service` /
`systemctl start` stays human-executed — remains correct for cluster
lifecycles and host mutation, but it leaves host-level datapath reads
(`bpftool`, `ss -tnp`, `iptables-save -c`, `tc`, `ip route get ... iif`,
`conntrack -L`, `ptcpdump`) gated on a human relay loop. ODD T2
(`odd/tasks/datapath-debug-harness.md`) asks for an autonomous read path that
kills ~90% of those roundtrips without opening a write path.

## Decision

Authorize exactly two scoped mechanisms, both read-first and audited:

1. **Scoped read-only doas wrapper.** A root-owned script at an exact path
   (reference implementation: `scripts/cilium-debug-wrapper.sh`) that dispatches
   a fixed allowlist of subcommands with fixed argv — `bpftool` show/dump,
   `ss`, `iptables-save`, `tc`, `ip`, `conntrack -L`, `ptcpdump` — and denies
   everything else with a non-zero exit plus stderr. No argument
   interpolation: user input selects one of the fixed argv vectors, never a
   shell string. The `doas.d` snippet permits `nopass` for EXACTLY that script
   path (reference: `scripts/cilium-debug-wrapper.doas.conf`). Never a blanket
   NOPASS, never write commands. The allowlist is the audit boundary: writes
   stay human-gated per operation.
2. **Ephemeral privileged debug pod.** A reference manifest
   (`docs/guides/debug-pod-ephemeral-reference.yaml` — deliberately kept
   under `docs/guides/`, never under `apps/`, `clusters/`, `infrastructure/`
   or `tofu/`, so Flux never reconciles it) with `hostNetwork` + `hostPID` +
   `privileged` + `runAsUser 0` and net-debug tooling
   (curl/wget/tcpdump/bpftool/iptables/conntrack, bpffs `hostPath`). Created
   on demand, driven by the agent via `kubectl exec` (no tty-ticket problem,
   k8s-audited), DELETEd on close per the runbook
   (`docs/guides/debug-pod-ephemeral-runbook.md`). Ephemeral by contract: a
   standing privileged pod is a different proposal and is NOT authorized here.

**Honesty note (from T2, normative):** the debug pod is root-equivalent access
through k8s RBAC — it relocates trust and audit, it does not reduce it.
Disruptive writes from it keep the explicit per-operation human-gate rule:
every mutating command inside the pod requires a separate human order.

**Scope of the standing doctrine (not a silent contradiction):** the
`k3d-local-dev` rule "agent never runs sudo" continues to govern cluster
lifecycles (k3d create/delete, `rc-service`/`systemctl`, socket setup) and all
host writes. This ADR carves exactly two exceptions: (i) read-only datapath
inspection through the wrapper allowlist, and (ii) read-first diagnosis inside
an ephemeral, deleted-on-close debug pod. Anything outside those two
mechanisms — blanket `nopass`, wrapper writes, a standing pod, live-state
merge-back — remains forbidden.

## Consequences

### Positive

- **Roundtrips collapse:** read-only datapath evidence no longer needs a human
  relay batch; the tty-ticket problem disappears for reads.
- **Audit boundary is mechanical:** fixed argv per subcommand plus an exact-path
  `permit nopass` means the reviewer audits a closed list, not a policy.
- **Pod access is k8s-audited:** `kubectl exec` leaves an API audit trail that
  host `doas` batches do not.
- **Ephemerality is contractual:** DELETE-on-close plus a non-reconciled
  location means no privileged residue between incidents.

### Negative / Trade-offs

- **Trust relocates, not shrinks:** anyone who can create the debug pod has
  root-equivalent access; RBAC scoping and audit review carry that weight.
- **Wrapper allowlist needs maintenance:** new tools require a new ADR-scoped
  addition, not an ad-hoc flag.
- **No write autonomy gained:** disruptive operations still block on a human
  order per operation — deliberately.

## Related ADRs

- **Related:** [ADR-080](080-agent-observer-read-only-access.md) (eyes-without-hands RBAC; this ADR extends the read path to host datapath)
- **Related:** [ADR-110](110-host-level-datapath-state-outside-gitops.md) on `forgejo/main` (host-level state the wrapper inspects but never owns)
- **Scopes (not supersedes):** the `k3d-local-dev` skill doctrine "agent never runs sudo" — cluster lifecycles and host writes stay human-executed
