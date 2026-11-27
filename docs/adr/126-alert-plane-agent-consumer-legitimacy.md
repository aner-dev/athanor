# ADR-126: Alert-Plane Consumer Legitimacy — Standing Read-Only Agent Lane, Repair Gated

- **Status:** Accepted
- **Date:** 2026-11-13
- **Deciders:** Aner
- **Technical Domain:** Observability (alert plane), Agent Harness, Security (host credentials)
- **Related ADRs:** ADR-029 (SOPS for the alerting path), ADR-071 (alerts-notifications pipeline record), ADR-092 (absence semantics), ADR-111 (host credential provisioning), ADR-115 (agent exec lanes — read-only by default, mutation by ceremony), ADR-124 (agent credential session cache), ADR-033 (node sleeps overnight), ADR-053 / ADR-055 (record shape)

## Context

Every record of the alert plane describes its terminal consumer as a human
device. ADR-029 settles that the alerting path's secrets come from SOPS; ADR-071
records the pipeline as two producer lanes into one `ntfy` sink; ADR-092 settles
that absence is signalled, not inferred. In all three the last hop is "the
maintainer's phone", and the convention's only consumer rule is a *shape* rule —
`docs/conventions/ntfy-topics-and-auth.md` rule 6, "subscribers get a distinct
user with `ro` on the topics they read" — which says nothing about whether a
non-human process may be a subscriber at all.

On 2026-11-13 a standing read-only agent lane was provisioned against that
broker: identity `agent-reader`, role `user`, `ro` on the four alert topics,
declared in the SOPS `ntfy-server-auth` Secret so a restart reprovisions it
identically, with its access token seated in the OpenBao **host** plane at
`secret/data/host/agent/ntfy-reader` and read through `mise run ntfy:agent --
poll <topic> [since]`. It was proved by effect, not by inspection: 20 cached
messages read across the four topics, the live `CiliumFqdnProxySilent` alert
observed firing (priority 5, `startsAt=2026-11-13T14:35:00Z`), and a publish
attempt with the reader's own token refused with `403`. Evidence:
`odd/tasks/agent-ntfy-reader.md`.

That implementation answered "can it be done" and left three things unanswered:

1. **Legitimacy.** Is an autonomous process a legitimate standing consumer of the
   alert plane, or is the consumer side human-only by construction? The repo has
   precedent for the *credential* half of that question (ADR-111, ADR-124) and
   for *cluster exec* reads (ADR-115), but nothing about subscriber legitimacy.
2. **The repair boundary.** "Read + summarize + propose, never fix" currently
   exists only as prose in an ODD task file and one guide. A deferral with no
   recorded bar is a deferral that gets re-litigated from zero, or quietly
   crossed.
3. **Class versus identity.** Without a class, every future consumer needs its
   own argument, and a "just let it publish one message" request has nothing to
   be measured against.

This ADR decides those three. It does not reopen the credential plane: where the
token lives, who fills the record, and why a read needs only the 6h session child
rather than the root token are settled in ADR-111 and ADR-124 and are referenced,
not restated.

## Decision

**D1 — The consumer side is classed, and there are exactly two classes.**
A consumer of the alert plane is either a **device** (a human-held subscriber) or
an **agent-read** (a standing, read-only process started by a human prompt).
A third class — anything that consumes and then *acts* — is not a variant of
`agent-read`; it requires an amendment to this ADR. Inventing one by convention
row or by a new identity is out of order.

**D2 — An `agent-read` consumer is legitimate only while all four hold.**
(a) Its ACL is `ro` on the topics it reads, and the token cannot publish —
verified by an attempted publish being **refused**, never by reading the ACL
alone. (b) The token lives in the OpenBao host plane per ADR-111, is never
committed, and is never shared with a device identity. (c) Its output is
report-only: read, summarize, propose, with every mutation remaining a separate
per-operation human authorization under ADR-115. (d) It is attended — a human
prompt starts the read; nothing schedules it. Losing any one condition demotes
the lane: a consumer that fails (a) is a producer and needs ADR-071's lane, and
one that fails (d) is the autonomous track this ADR keeps closed.

**D3 — Autonomous repair on the alert plane is not authorized, and the bar to
reopen it is cumulative.** All three must hold at once, and none of them holds
today: (i) a venue and ingress path that survive the node's nightly sleep
(ADR-033); (ii) a standing-grant amendment recorded as its own ADR — a
convention row is insufficient, because the failure mode is authority, not
procedure; (iii) a bounded runbook class whose authority shape matches
`docs/conventions/agent-privileged-ceremonies.md`. Repair is not the next step
of reading: reading carries read scope and a phone-sized blast radius, repairing
carries write authority against the cluster, and the two do not share a bar.

**D4 — Read-only is scoped twice: by ACL and by class.**
The mechanism is ACL-level, because an ntfy access token grants full access to
its user account and the ACL on the *user* is the real scope (convention §2 rule
8). This ADR adds the second scope: a consumer of this class may not publish even
if someone widens its ACL — widening the ACL is a class change, not a
configuration tweak. Anyone reviewing such an ACL edit should read this record
first.

**D5 — The register lives in conventions; this ADR holds only the class.**
Which identities exist is `docs/conventions/ntfy-topics-and-auth.md` §2 and the
host-plane record registry in `docs/conventions/host-credential-standard.md` §6.
ADRs are immutable (ADR-053 §3), so any closed enumeration inside an ADR is a
snapshot, never the register — the lesson ADR-124 §4 already produced when its
consumer list had to be extended in the convention rather than in the record.

## Consequences

**Accepted gains.** The consumer side becomes a decision with a class instead of
a series of ad-hoc identities, so the next consumer is argued against four
conditions rather than invented. The deferral of autonomous repair stops being
prose: it now has a cumulative bar, and a request to cross it is visible as such.
A reviewer who sees a second reader identity, or an `ro` ACL widened to `rw`,
has one document to point at.

**Accepted costs.** D1 makes each new consumer class an ADR, which is
deliberately slower than a convention row — and it is the slower path that keeps
the class count honest. D2(d) rules out scheduled reads, so a "poll the alerts on
a timer and push a digest" idea is out of order until D3 is revisited, even
though it needs no repair authority. That is intentional: an unattended reader is
the first component of an unattended actor, and the two would arrive in the same
review. D2 also makes the lane invisible to GitOps: the reader runs on the
workstation, no `Kustomization` reconciles it and no Flux health check watches
it, so its only health signal is the poll failing (exit 3 with the HTTP class).
That is a silent breakage mode and it is named here rather than discovered later
— the alternative, a reconciler-managed reader, would need a cluster-side
credential, which D2(b) forbids, and would put the consumer inside the failure
domain it is meant to observe.

**What this record does not decide.** The credential transport (ADR-111,
ADR-124), the topic taxonomy and routing (ADR-071, convention §1), absence
semantics (ADR-092), and whether the pipeline should add topics (convention §4)
are unchanged. The measured drifts found while proving the lane — the `:9444`
lane serving a chain the workstation cannot anchor, and `athanor-commands`
missing from convention §2 — are recorded in `odd/tasks/agent-ntfy-reader.md` and
belong to the `pki-rotation` and topic-registry lanes respectively, not here.

**Revisit triggers.** D3 is revisited when a venue that survives the node's sleep
exists and ADR-033's premise changes; D1 when a third consumer class is proposed
in writing; D5 when a convention and this record disagree — in which case the
convention wins for *which identities exist* and this record wins for *what class
they are*.
