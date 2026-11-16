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

### Amendment 2026-11-06 — second instance: converging persistence

Decision element 1 fixed the persistence form as a boot hook. That holds for the
first instance and does **not** hold for the second: the 2026-11-06 Gateway
outage (`docs/til/2026-11-06-transparent-socket-mark-clobber.md`) is fixed by a
rule that lives **inside `CILIUM_PRE_mangle`**, a chain the Cilium agent rebuilds
whenever it reinstalls its iptables ruleset — on any agent restart, image bump or
rollout, not only at boot.

The persistence form follows the loss event, not the instance number:

- state lost at boot only → `local.d` boot hook (instance 1);
- state lost at an arbitrary moment → an idempotent `converge` on a schedule,
  which subsumes the boot case. A hook would be green at every boot and still
  leave the Gateway down after the first image bump.

On this node the schedule is `cronie` (the host runs OpenRC, not systemd): one
crontab line, `* * * * *`, invoking the installed script through a narrow `doas`
exception — the same shape as `athanor-gwdiag`. A first draft of this amendment
specified systemd units; that was wrong for this host and is recorded here
because the mistake is instructive: ADR-110's own text said `local.d`, and the
platform has to be read before the persistence mechanism is chosen, exactly like
the `doas.d` drop-in that a previous session assumed and this one measured to be
inert.

Instance 2 sources: `scripts/cilium-pre-mangle-guard.sh` (the executable
`status` / `converge` / `remove` form required by element 1) and
`scripts/cron/cilium-pre-mangle-guard.cron` (the crontab line plus its install
notes). Two properties are part of the declaration because they are what make
the reconciler trustworthy rather than decorative:

- a refused read (`EPERM` on the chain) reports `UNREADABLE` and exits 21; it is
  never reported as a missing rule. Silence must not be read as health — the
  rule this ADR exists for was invisible for exactly that reason. The same
  applies to the scheduler: `doas` strips the environment, so the ntfy endpoint
  is read by the script from `/etc/cilium-pre-mangle-guard.env`, never exported
  from the crontab where it would silently never arrive.
- notification fires only when a run **enters** a non-ok outcome. A silent repair
  would delete the evidence that the state keeps being lost, which is the signal
  that the upstream bug is still live.

Removal condition (instance 2): remove the guard, its units and this amendment
when a Cilium version stops clobbering the mark (the `IP_TRANSPARENT`
reproduction leaves `in_martian_src` flat and `PRE2 MARK` at `0x35080f01`), or
when Cilium drops iptables — `converge` then exits 20 on every run and says so.

### Amendment 2026-11-16 — instance 2 is observable, not just declared

The 2026-11-06 amendment declared instance 2 and its removal condition. What it
did not establish is that anyone would ever know it stopped working. Measured on
2026-11-16: `/var/lib/cilium-pre-mangle-guard/repaired-total` reached **236**
(226 at the nine-day mark, roughly one repair per hour), and **no series, gate,
check or test in this repo read it**. The state existed, wrote itself correctly
every minute, and was invisible. An hourly dependency observable only by catting
a file on the node is not governed; it is hoped for.

Decision element 3 already said the declaration must not introduce new privilege
or credentials. The export therefore rides the path that exists: the guard writes
`metrics.prom` into its own state directory (atomically, mode `0644`), and
node-exporter collects it with
`--collector.textfile.directory=/host/root/var/lib/cilium-pre-mangle-guard/textfile`
through the host-root mount it already had for `--path.rootfs`. No new volume,
no new capability, no second process on the node, no credential. The trailing
subdirectory is not tidiness: a textfile directory is a shared namespace, and one
foreign `.prom` with a conflicting `# HELP` makes client_golang reject the whole
gather, so the artifact gets a directory only this script writes.

The alerting contract is part of the declaration, because a threshold nobody
wrote down is a threshold that gets "tuned" the first time it is inconvenient:

- **staleness** — `time() - cilium_pre_mangle_guard_last_run_timestamp_seconds >
  300` (five consecutive missed runs of a one-minute cron) is critical: while it
  does not run, a rebuilt chain leaves the Gateway unprotected and silent;
- **in place** — `cilium_pre_mangle_guard_in_place == 0` is critical. This is the
  script's own verdict, and `0` is a measurement: `UNREADABLE` must never be
  reported as health, which is the failure mode this ADR was born from;
- **churn** — `increase(cilium_pre_mangle_guard_repaired_total[1h]) > 10` is a
  *warning*, deliberately well above the measured ~1/hour baseline. Repairing is
  normal here; only the rate is informative, and it points at agent restarts,
  not at the guard;
- **absence** — `absent(...)` is critical after 15m. Absence is not health: while
  there is no series at all, the staleness rule cannot fire, so the guard's
  health becomes unobservable rather than fine.

What this amendment does **not** do: it does not move the guard into GitOps.
Element 4 is unchanged, and the reason is now measured — the counter rises
*because* the agent rebuilds the chain, so a guard that ran inside
reconciliation would compete with the agent that deletes it.

Removal condition: the same as instance 2, plus the series. When the guard
retires, its artefact and this amendment retire together; while the script is
installed and the export flag remains, the `absent` rule is what notices if
either is reverted out from under the cluster.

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
- Instance 2: `scripts/cilium-pre-mangle-guard.sh`,
  `scripts/cron/cilium-pre-mangle-guard.cron`,
  `tests/scripts/test-cilium-pre-mangle-guard.sh`.
- `docs/til/2026-11-16-a-fix-that-repairs-hourly-is-a-dependency.md` (why its
  own counter is the alarm, and how the thresholds were derived).
- `odd/tasks/host-plane-guard-observability.md` (the work this amendment
  records).
- `docs/guides/host-plane-guard-operations.md` (install, verify, alert meanings,
  rollback, known failure modes).
- `docs/til/2026-11-06-transparent-socket-mark-clobber.md` (mechanism, the
  `in_martian_src` instrument, the `IP_TRANSPARENT` reproduction).
- Upstream comment with the reproduction and this guard:
  `cilium/cilium#49784` (`issuecomment-6661634566`), plus `#16166` (netfilter
  interop umbrella) and `#12879` (Cilium intends to remove iptables — the day
  that lands, instance 2 retires itself with exit 20).
