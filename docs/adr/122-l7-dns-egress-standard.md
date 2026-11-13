# ADR-122: L7 DNS Egress Standard (DNS-Only, `rules.dns` + `toFQDNs`)

- **Status:** Proposed
- **Date:** 2026-11-13
- **Deciders:** Aner
- **Technical Domain:** Networking (Cilium), DNS Egress

## Context

Cilium offers two different L7 egress vehicles, with two very different cost
envelopes: a DNS redirect (`rules.dns` + `toFQDNs`) that turns a policy's
domain names into learned IPs, and an HTTP L7 proxy (`rules.http`) that puts
an Envoy instance in the path of every workload that uses it. Nothing in the
repo said which one is *the* FQDN egress vehicle, so each new CNP re-derived
the answer — and the two failures recorded below are what that ambiguity
costs.

**L1 finding — a `toFQDNs` peer without a `rules.dns` block never learns.**
The DNS redirect is installed from the policy's `dns` rules, never from a
`toFQDNs` peer. A CNP that names an FQDN peer and omits the `dns` rules block
gets no redirect at all: the pod's DNS lookups are dropped by policy (drop
reason 113), the FQDN cache stays empty, and the FQDN peer never resolves to
an IP — so the egress the policy was written to allow is denied. The symptom
reads as "the CNP is wrong"; the actual fault is one missing block.

**L2 finding (2026-11-13) — with the redirect installed, the proxy stayed
mute.** Two independent canaries, 3.5 minutes each, on the `ddns-updater`
path, with the redirect installed *and* `xt_TPROXY` loaded *and*
`accept_local=1` set on all 69 `lxc*` interfaces: the proxy never answered.
Observed on both canaries — `EAI_AGAIN` from the pod, `cilium fqdn cache
list` empty, the Job ended `Failed`, and `cilium monitor` showed neither
a drop verdict nor a proxy verdict for those queries. Two independent
canaries rule out "the redirect did not install" and "the return path was
rejected"; they leave the DNS-L7 proxy hop itself as the failing element on
this single-node.

**Consequence — FQDN learning of new domains is blocked here.** Until a green
canary exists (FQDN cache rows present *and* the canary workload reaches
`Completed`), `toFQDNs` cannot be used to admit a new domain on this node.
The fix branch `fix/cilium-fqdn-dns-rule` is held with **no PR** (S4):
merging it today installs a redirect that cannot serve, which is a DNS
regression for every workload whose policy it reaches. `toCIDRSet` is a
bounded workaround, taken only on explicit human order. An upstream report
is drafted but **parked** — filing it is the operator's action, not an
agent's.

## Decision Drivers

- **One outcome, one vehicle.** FQDN egress has exactly one vehicle that has
  ever worked here, and keeping a second one for the same outcome doubles the
  failure surface without adding a capability.
- **The cost asymmetry is real and measured in effort, not in a blog post.**
  The DNS path is cheap: one kernel redirect plus one proxy hop per query. The
  HTTP path is expensive: an Envoy L7 proxy *per workload*, with its own
  lifecycle, its own memory envelope, and its own policy language to review.
  The TIL pair records this split (`L7-DNS cheap` vs `L7-HTTP expensive`) so
  the two are never traded silently for each other again.
- **A standard that cannot yet be exercised is still worth declaring.**
  Without it, every new CNP re-learns the L1 lesson, and a reviewer cannot
  tell an intentional FQDN peer from an unexamined one. The blocking
  condition belongs in a record, not in a chat log.
- **Layer ownership stays clean.** ADR-037 owns the CoreDNS data plane; this
  ADR owns only the CNP-side egress vehicle. Neither restates the other.
- **The failure mode of the undeclared choice is a silent deny.** Policy drop
  reason 113 carries no self-explaining signature, so the missing block is
  expensive to diagnose and cheap to prevent.

## Decision

1. **Standardize `rules.dns` + `toFQDNs` as the FQDN egress vehicle.** Every
   FQDN egress peer is a *pair*: a `dns` rules block selecting the workload's
   DNS traffic to the cluster DNS peer (ADR-037 baseline), plus `toFQDNs`
   naming the domains. Never `toFQDNs` alone.
2. **Keep `rules.http` explicitly out of scope.** Do not adopt, extend, or
   copy a `rules.http` block under this standard. HTTP L7 egress carries a
   separate cost envelope — an Envoy L7 proxy per workload — and requires its
   own evaluation and its own record. This ADR neither blesses nor forbids it;
   it removes it from FQDN egress so the two are not conflated by default.
3. **Gate every `toFQDNs` rollout on a green canary.** Green means: the FQDN
   cache carries rows for the intended names **and** the canary workload
   reaches `Completed`. Anything else is blocked — no new `toFQDNs` peer, no
   widened `matchPattern`, no manifest merged in anticipation of the fix.
4. **Treat `toCIDRSet` as a bounded workaround, never a substitute.** Take it
   only on explicit human order, and carry the reason plus a removal
   condition in the CNP comment, so the exception cannot become folklore —
   ADR-110's declaration discipline applied to policy.
5. **Hold the fix branch, and re-open it only against a measurement.**
   `fix/cilium-fqdn-dns-rule` stays unmerged and without PR until the gate in
   element 3 is green. The hold lives here so it is not a session memory.
6. **Record the upstream report without filing it from an agent.** The report
   is drafted and parked; filing is an operator action. When it is filed, its
   reference is added to this ADR, and when the gate turns green this ADR's
   blocking consequence is replaced, not deleted.

## Consequences

### Positive

- **One vehicle, one review rule.** A reviewer checks a CNP against one
  pattern: FQDN peer paired with a `dns` rules block, or the peer does not
  ship.
- **Cheap by construction.** No per-workload Envoy on the egress path means no
  per-workload data-path memory or CPU envelope to size, justify, and watch.
- **The incident becomes a gate.** "`toFQDNs` does not learn here" is written
  down once, with the exact green condition, instead of being rediscovered in
  every task that needs an external domain.
- **The expensive lane stays unsized on purpose.** Because `rules.http` is
  out, no one inherits an L7-HTTP cost envelope they never evaluated.

### Negative / Trade-offs

- **The standard is not usable live today.** It blesses a vehicle this node
  cannot yet serve; any `toFQDNs` rule merged before the canary is green is
  aspirational, not working.
- **Existing merged `toFQDNs` peers inherit the risk.** They are evidence of
  intent, not proof of function — verify them against the gate, do not assume
  them correct because they are merged (`apps/ddns-updater/base/networkpolicy.yaml`,
  `apps/renovate/base/networkpolicy.yaml`, `apps/forgejo-runner/base/networking/cnp.yaml`,
  `apps/portfolio-site/base/networking/cnp-cloudflared.yaml`,
  `apps/media/base/networking/cnp.yaml`,
  `infrastructure/controllers/core/security/cert-manager/base/networking/cnp.yaml`).
- **The gate is manual.** Nothing in CI proves "green canary", so element 3 is
  a review obligation until something mechanical exists — and a reviewer on a
  stale worktree can miss this ADR entirely (doctrine currency, ADR-087).
- **New-domain onboarding has no working path** except an explicitly ordered
  `toCIDRSet`, which trades the FQDN guarantee for IP pinning and a second
  thing to keep current.
- **Parked evidence stays local.** An unfiled upstream report buys no
  corroboration and no fix timeline, and the same bug may be reported
  elsewhere first, leaving ours a duplicate.
- **Single-node, two-canary evidence.** It isolates the failing element here;
  it does not prove a cluster-wide cause. A different node, a Cilium upgrade,
  or an upstream fix can invalidate it — which is exactly why the gate, not
  the diagnosis, is the binding condition.

## Related ADRs

- ADR-037 (CoreDNS Egress/Ingress Baseline) — the data-plane DNS baseline
  this standard assumes and does not restate.
- ADR-061 (Cilium Peer-Selector Standard) — how peers are selected; the
  FQDN peer shape must obey it.
- ADR-081 (Cilium Selector Implementation Standard) — the executable
  authoring mechanics a `dns` / `toFQDNs` block is written against.
- ADR-086 (Cilium Peer Selection for Platform Actors) — which identity a
  platform actor's egress rule must select.
- ADR-110 (Host-Level Datapath State Outside GitOps) — the declaration
  discipline reused here for `toCIDRSet` exceptions and their removal
  conditions.
- ADR-053 (ADR Lifecycle Standard) + ADR-055 (ADR Governance Standard) — the
  metadata and INDEX rules this record is written under.

## References

- `odd/tasks/fqdn-egress-recovery.md` (to land separately; untracked at time
  of writing) — L6, the plan this ADR closes the decision half of (the S4
  hold on `fix/cilium-fqdn-dns-rule`).
- `docs/til/2026-11-13-standalone-dns-proxy-roi-negativo.md` (to land
  separately; untracked at time of writing) — why the DNS path is cheap and
  the HTTP path is not (the cost split in the Decision Drivers).
- `docs/til/2026-11-13-accept-local-b0-refuted.md` (to land separately;
  untracked at time of writing) — the `accept_local` / B0 canary that refuted
  the return-path hypothesis.
- Upstream: `cilium/cilium#48706` and family (DNS proxy / FQDN cache
  behaviour under L7 policy).
- In-repo evidence of existing FQDN peers: the six CNP paths named under
  Consequences (Negative).
