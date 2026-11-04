# ADR-110: Host-Level Datapath State Outside GitOps Ownership

- **Status:** Proposed
- **Date:** 2026-11-04
- **Deciders:** Aner
- **Technical Domain:** Networking (Cilium), Node Operations, GitOps boundaries

## Context

The 2026-11-04 Gateway outage
(`docs/research/postmortem-2026-11-04-gateway-proxy-return.md`) was fixed by a
single kernel-routing entry, not by any reconciled manifest:

```sh
ip rule add priority 9 fwmark 0x0a00/0xfff000 lookup local
```

`cilium-envoy` stamps Gateway/Ingress L7 upstream sockets with `fwmark
0x80b00` (egress-proxy magic `0x0b00` + reserved `ingress` identity `8<<16`),
and Cilium installs the matching `ip rule` for the egress-proxy magic only
when IPsec or WireGuard encryption is enabled (`requireFromProxyRoutes`,
`pkg/proxy/routes.go`). Without encryption the proxy-return reply (mark
`0xa00`) falls into the generic `0xa00/0xf00 → table 2005` rule whose only
route re-forwards the packet instead of delivering it to the waiting socket.
Upstream: `cilium/cilium#46422` (same mark, same signature) and `#49784`
(ours).

The fix is currently applied on the live node and persisted via OpenRC
`local.d` (`/etc/local.d/cilium-proxy-return-rule.start`, driven by
`scripts/cilium-proxy-return-rule.sh`). No Flux `Kustomization`,
`HelmRelease`, or manifest owns it, and none can: `ip rule` entries are
kernel runtime state, installed in an order that depends on which daemon
(Cilium, Tailscale, the rest) starts first at each boot. This ADR does not
decide the rule. It decides the class: **how host-level datapath state that
GitOps does not own is declared, verified, and retired.** The `ip rule` is
the first instance, not the subject.

## Decision Drivers

- The hole was always present; the 2026-11-02 reboot changed the `ip rule`
  install order and made it active. Runtime state has no declarative diff,
  so GitOps drift detection never saw it.
- Flux reconciles desired state onto the cluster; it cannot sequence or own
  node-boot ordering (ADR-014: Tofu provisions, GitOps reconciles — and
  neither owns kernel runtime).
- A host fix with no declared removal condition becomes permanent folklore:
  it survives the upstream fix, shadows future Cilium rules, and nobody
  remembers why it exists.
- Priority 9 sits directly above Cilium's own priority-9/10 proxy rules. A
  shadowing rule needs its blast radius on record, not in someone's shell
  history.

## Decision

1. **Host-level datapath state is declared in exactly two places, never in
   chat logs.** The executable form is an idempotent script under `scripts/`
   (`status` / `add` / `remove`, safe to re-run); the persistence form is a
   boot hook the node already runs (OpenRC `local.d`, `*.start`,
   root:root 0755). One instance = one script + one hook, named after the
   state it carries.
2. **Application after a reboot is guaranteed by the hook, and drift is
   detected by re-running `status`, not by assuming the hook ran.** The
   script's `status` subcommand is the detector (exit non-zero = rule
   missing); the postmortem's reboot verification is the proof the hook
   works, repeated at the next real boot, not asserted once.
3. **Every instance carries its removal condition in the ADR record and as a
   comment at the hook.** For this first instance: remove the rule and the
   hook when upstream Cilium installs the egress-proxy rule without
   requiring encryption (the fix for `#49784` / `#46422`), verified by `ip
   rule show` containing Cilium's own proxy-return entry on an unpatched
   boot. Until then the rule stays, and its presence is intentional, not
   forgotten.
4. **Ownership is the node operator (human), not Flux.** GitOps owns
   everything it can reconcile; this class is explicitly outside that
   boundary. The operator applies, verifies, and retires it; the repo
   records the declaration, the risk, and the removal condition.

## Consequences

### Positive

- The next boot-order surprise has a known shape to check (`ip rule show`
  vs the declared instance) instead of a fresh multi-day diagnosis.
- The workaround cannot silently become permanent: the removal condition is
  tied to an upstream issue number, so closing that issue triggers removing
  this state.
- Flux's ownership boundary stays clean: no manifest pretends to manage
  kernel runtime, and no reviewer has to guess why a rule exists.

### Negative / Trade-offs

- **Shadowing risk, stated plainly:** priority 9 wins over Cilium's own
  priority-9/10 rules for every packet marked `0x0a00/0xfff000`. Evaluated
  before applying: the cluster runs zero L7-egress policies, the only
  legitimate users of table 2005, so nothing depends on the overridden jump
  today. If an L7-egress policy ever lands, this rule must be re-evaluated
  first — it would divert that policy's proxy-return traffic to `local`.
- One more non-reconciled thing to verify after each reboot; mitigated by
  the idempotent script (re-run costs one command).
- ADR-083's premise stays as corrected: node-local consumption via
  ClusterIP remains sound on its own merits (no hairpin, no VIP
  dependency), independent of this routing fix.

## Related ADRs

- ADR-014 (Separation of Provisioning and Workloads) — the ownership
  boundary this ADR extends to kernel runtime: neither Tofu nor GitOps owns
  it.
- ADR-083 (Node-Local Consumption via ClusterIP) — parallel path for node
  processes; unaffected by this fix, and this fix does not revive its
  falsified "unreachable by construction" premise.
- ADR-050 (Gateway API via LoadBalancer Services) — Gateway exposure axis;
  the VIP contract this rule protects.
- ADR-087 (Base Integrity Is Machine-Verified) — host state of this class
  is invisible to base-integrity checks by design; that is why it needs its
  own declaration discipline.

## References

- `docs/research/postmortem-2026-11-04-gateway-proxy-return.md` §§4, 5, 7
  (root cause, why telemetry was silent, the fix).
- Upstream: `cilium/cilium#49784` (ours), `cilium/cilium#46422` (same mark,
  same signature).
- `scripts/cilium-proxy-return-rule.sh` (executable declaration),
  `/etc/local.d/cilium-proxy-return-rule.start` (boot persistence).
