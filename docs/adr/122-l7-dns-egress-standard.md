# ADR-122: L7 DNS Egress Standard (FQDN egress unavailable here, proxy-first)

- **Status:** Accepted
- **Date:** 2026-11-13 (accepted 2026-11-17, after the blocker was named and a working vehicle was proven)
- **Deciders:** Aner
- **Technical Domain:** Networking (Cilium), DNS Egress

## Context

Cilium offers two different L7 egress vehicles, with two very different cost
envelopes: a DNS redirect (`rules.dns` + `toFQDNs`) that turns a policy's
domain names into learned IPs, and an HTTP L7 proxy (`rules.http`) that puts
an Envoy instance in the path of every workload that uses it. Nothing in the
repo said which one is *the* FQDN egress vehicle, so each new CNP re-derived
the answer — and the failures recorded below are what that ambiguity costs.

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

**L3 finding (2026-11-15) — the blocker has a name.** The failing element is
the pod→L7 hand-off, isolated in
`docs/research/postmortem-2026-11-15-datapath-handoff.md` §4a: the redirect
installs and the queries are delivered nowhere. Everything downstream follows
from that one hop, which is why "try another `matchPattern`" never helped.
Two standing guards exist because of it: DNS must stay strictly L4
(`tests/scripts/test-ccnp-dns-l7-absent.sh`, a GATE), and relanding `rules.dns`
requires `received > 0` on the engaged proxy *before* the gate is deleted —
order A→B in `odd/tasks/fqdn-egress-recovery.md`.

**L4 finding (2026-11-15) — the measured verdict over time.** 
`docs/til/2026-11-15-dns-proxy-engage.md` records it without hedging:
`toFQDNs` egress never worked on this cluster. Ten workloads carry authored
FQDN lanes and **none** has evidence of carrying a packet; radarr, lidarr and
beets state it in their own policy comments (`FQDN proxy received=0, cache
empty`). A rule that is merged, plausible and inert is the most expensive kind
of mistake here, because review reads it as reachability.

**L5 finding — the cluster already solved the problem another way.** The
`media` family reaches external HTTP APIs through the in-family **gost
forward proxy** (`HTTP_PROXY`/`HTTPS_PROXY` → `gost.media.svc.cluster.local:8888`),
and gost makes the outbound call under its own `toEntities: [world]`
:80/:443 lane (`apps/media/gost/base/networking/cnp.yaml`). Each client keeps
one narrow `toEndpoints` peer; the destination set stays enumerable in exactly
one place. `apps/media/radarr/base/README.md` ("Metadata path: `toFQDNs` inert,
gost live") records the migration, and radarr/beets run on it today. This
vehicle needs no DNS proxy, no FQDN cache, and no upstream fix.

## Decision Drivers

- **One outcome, one working vehicle.** FQDN egress has zero working vehicles on
  this node today, and exactly one working *substitute* that is proven in
  production here. A standard that does not name it leaves every new workload
  to rediscover the failure.
- **The cost asymmetry is real and measured in effort, not in a blog post.**
  The DNS path is cheap: one kernel redirect plus one proxy hop per query. The
  HTTP path is expensive: an Envoy L7 proxy *per workload*. The gost path is
  cheap for a different reason: it is one shared process with one policy, and
  the clients pay only a narrow peer. The split is recorded so the three are
  never traded silently for each other again.
- **An inert rule is worse than an absent one.** An absent peer fails loudly at
  review. A `toFQDNs` peer that never learns fails as `EHOSTUNREACH` in
  production while the manifest reads as permissive — and the operator has no
  reason to suspect the policy, because the policy looks right.
- **Layer ownership stays clean.** ADR-037 owns the CoreDNS data plane; the
  postmortem owns the hand-off diagnosis; this ADR owns only the CNP-side
  egress vehicle. None restates another.
- **The blocking condition belongs in a record.** Without it, every new CNP
  re-learns L1 and a reviewer cannot tell an intentional FQDN peer from an
  unexamined one.

## Decision

1. **The DNS-L7 vehicle is unavailable, not standardized.** `toFQDNs` (with or
   without `rules.dns`) is **not an admissible egress peer form on this
   cluster** until the pod→L7 hand-off is fixed and the canary in element 5 is
   green. Any `toFQDNs` peer merged before then is aspirational, and writing one
   is a defect rather than a preference. It is *not* a shape that becomes
   correct when paired with `rules.dns`: L2 measured the pair failing too.
2. **Choose the egress peer form in this order, and stop at the first form that
   expresses the intent.**
   1. **In-cluster forward proxy** — the default for a workload that must reach
      an external HTTP(S) API. One `toEndpoints` peer on the proxy port, the
      destination set enumerated once in the proxy's own policy. Precedent:
      `apps/media/gost/base/networking/cnp.yaml`.
   2. **Address lane** (`toCIDRSet`) — when the destination publishes stable
      ranges and no proxy fits. It needs no proxy, no cache and no pattern
      level, which is why `apps/portfolio-site/base/networking/cnp-cloudflared.yaml`
      chose it over `toFQDNs`. A CDN-fronted name does **not** qualify:
      allowlisting a shared rotating pool is wider than the name it replaces.
      Carry the reason and a removal condition in the CNP comment (ADR-110
      declaration discipline).
   3. **`toFQDNs`** — the last resort, and only behind a green canary. The
      `rules.dns` shape it would then need is decided by the re-land PR in
      `odd/tasks/fqdn-egress-recovery.md`, not by this ADR, because the required
      shape is a function of the hand-off fix.
3. **Keep `rules.http` explicitly out of scope.** Do not adopt, extend, or copy
   a `rules.http` block under this standard. Per-workload Envoy carries its own
   cost envelope and needs its own record; this ADR neither blesses nor forbids
   it.
4. **An egress rule must carry evidence next to it.** A comment that cites a
   reader as if it were reachability, without a measured state, is the defect
   this ADR exists to prevent. Reviewers check the form first, the evidence
   second.
5. **Hold the fix branch, and define green once.** `fix/cilium-fqdn-dns-rule`
   stays unmerged and without PR until green, where green means: the FQDN cache
   carries rows for the intended names **and** the canary workload reaches
   `Completed`, with `received > 0` on the engaged proxy proven first. The hold
   lives here so it is not a session memory.
6. **Record the upstream report without filing it from an agent.** The report is
   drafted and parked; filing is an operator action. When it is filed its
   reference is added here, and when the canary turns green this ADR is
   **superseded, never relaxed**.

## Consequences

### Positive

- **One review rule, no ambiguity.** A reviewer checks one thing: is the peer
  form one of the three, in order, with its evidence? An inert `toFQDNs` peer
  fails review instead of failing in production.
- **The cluster's real solution is now written down.** gost was production
  practice for months before any record blessed it; the next workload no longer
  has to reverse-engineer it from radarr's env block.
- **Cheap by construction.** No per-workload Envoy on the egress path, and no
  per-workload DNS-proxy dependency.
- **The incident becomes a gate with a name.** "The pod→L7 hand-off is broken"
  is written once, with the postmortem, the TIL and the recovery order.

### Negative / Trade-offs

- **A proxy is a shared dependency.** A workload that needs an external API now
  depends on gost being up and on its `toEntities: [world]` lane staying the one
  place where breadth is allowed. That trade is explicit here rather than
  accidental in ten CNPs.
- **`toFQDNs` debt is now visible as debt.** Ten merged lanes
  (`apps/media/base/networking/cnp.yaml`, `apps/media/radarr/…`,
  `apps/media/lidarr/…`, `apps/media/beets/…`,
  `apps/forgejo-runner/base/networking/cnp.yaml`,
  `apps/renovate/base/networkpolicy.yaml`,
  `apps/ddns-updater/base/networkpolicy.yaml`) remain inert. They are evidence
  of intent, not function; removing them is tracked cleanup, not a prerequisite
  of this ADR.
- **Address lanes pin IPs.** Where the proxy is not an option, the guarantee
  degrades to "these ranges today", with a second thing to keep current.
- **The gate is manual.** Nothing in CI proves "green canary", so element 5 is a
  review obligation until something mechanical exists — and a reviewer on a
  stale worktree can miss this ADR entirely (doctrine currency, ADR-087).
- **Single-node evidence.** The hand-off diagnosis isolates the failing element
  here; it does not prove a cluster-wide cause. A node change, a Cilium upgrade
  or an upstream fix can invalidate it — which is why the gate, not the
  diagnosis, is the binding condition.
- **Parked evidence stays local.** An unfiled upstream report buys no
  corroboration and no fix timeline.

## Related ADRs

- ADR-037 (CoreDNS Egress/Ingress Baseline) — the data-plane DNS baseline this
  standard assumes and does not restate.
- ADR-061 (Cilium Peer-Selector Standard) — how peers are selected; the proxy
  peer obeys it.
- ADR-081 (Cilium Selector Implementation Standard) — the executable authoring
  mechanics a peer form is written against.
- ADR-086 (Cilium Peer Selection for Platform Actors) — which identity a
  platform actor's egress rule must select.
- ADR-110 (Host-Level Datapath State Outside GitOps) — the declaration
  discipline reused here for `toCIDRSet` exceptions and their removal
  conditions.
- ADR-053 (ADR Lifecycle Standard) + ADR-055 (ADR Governance Standard) — the
  metadata and INDEX rules this record is written under.

## References

- `docs/research/postmortem-2026-11-15-datapath-handoff.md` §4a — the named
  blocker: the pod→L7 hand-off. Every other fact in this ADR follows from it.
- `docs/til/2026-11-15-dns-proxy-engage.md` — the engagement attempt and its
  verdict: `toFQDNs` egress never worked on this cluster.
- `odd/tasks/fqdn-egress-recovery.md` — the recovery plan and its A→B order
  (`received > 0` before the DNS gate is deleted).
- `tests/scripts/test-ccnp-dns-l7-absent.sh` — the GATE that keeps the DNS plane
  strictly L4 in the meantime.
- `docs/til/2026-11-13-standalone-dns-proxy-roi-negativo.md` — why the DNS path
  is cheap and the HTTP path is not.
- `docs/til/2026-11-13-accept-local-b0-refuted.md` — the `accept_local` / B0
  canary that refuted the return-path hypothesis.
- Working vehicle: `apps/media/gost/base/networking/cnp.yaml`,
  `apps/media/radarr/base/helm-release.yaml:122-137`,
  `apps/media/radarr/base/README.md` ("Metadata path: `toFQDNs` inert, gost
  live").
- Address-lane precedent: `apps/portfolio-site/base/networking/cnp-cloudflared.yaml`
  (documented abandonment of `toFQDNs` for a CDN-fronted name).
- Inert FQDN peers, kept as evidence-of-intent: `apps/media/base/networking/cnp.yaml`,
  `apps/media/radarr/base/networking/cnp.yaml`,
  `apps/media/lidarr/base/networking/cnp.yaml`,
  `apps/media/beets/base/networking/cnp.yaml`,
  `apps/forgejo-runner/base/networking/cnp.yaml`,
  `apps/renovate/base/networkpolicy.yaml`,
  `apps/ddns-updater/base/networkpolicy.yaml`,
  `infrastructure/controllers/extended/observability/victoriametrics/base/networking/cnp-fqdn-egress-canary.yaml`.
- Upstream: `cilium/cilium#48706` and family (DNS proxy / FQDN cache behaviour
  under L7 policy).
