---
name: cilium-datapath-debug
description: >
  Trigger: gateway 503, upstream connect timeout, cx_connect_fail, datapath,
  fingerprint, ip rule, fwmark, skb, reply lost, kfree_skb. Read-only
  live-node diagnosis of Cilium datapath failures: symptom fingerprints, the
  8-rung evidence ladder, and the anti-patterns earned in the 2026-11-04
  proxy-return incident. Diagnosis only.
license: Apache-2.0
---

# Cilium Datapath Debug (Read-Only Diagnosis)

You diagnose a live node's Cilium datapath when traffic dies somewhere between
Envoy and the pod. Intent (S1): reach the deciding measurement in minutes, not
hours, by climbing the evidence ladder in order — never by merging knobs and
hoping. Source incident:
`docs/research/postmortem-2026-11-04-gateway-proxy-return.md`.

## Activation Contract

Use this skill when the symptom is a datapath failure (Gateway 503s, Envoy
upstream timeouts, connections stuck in SYN-SENT, replies that never arrive).
Its domain is **read-only diagnosis on the live node**: run measurements,
read counters, attribute the fault. It does NOT own CNP authoring
(`design-cilium-policy`) or pre-merge validation (`k3d-local-dev`) —
reference those skills, do not duplicate them. One knob per cycle, with its
discriminator measured *before* the merge, and the cycle ending in live
verification plus rollback ready. A knob without a prior discriminator is a
roulette spin, not a diagnostic step.

## Hard Rules

- **An empty `cilium-dbg monitor --type drop` is NOT evidence of health.**
  A packet that dies in policy routing is forwarded, not dropped: there is
  no drop event, no NAT entry, no netfilter counter, no movement in
  `Tcp:InErrs`/`InCsumErrors`/`AttemptFails`/`TcpExt:ListenDrops`. Silence
  across all three planes (Cilium, netfilter, TCP stack) is the signature
  of a routing death, not of a healthy path.
- **Never skip a ladder rung without a measurement.** Each rung is discarded
  by evidence, never by hypothesis. "The pod is healthy" discards nothing
  about the path: kubelet probes 1/1, direct-to-pod 200 in 0.8ms, and
  pod→pod fine all coexisted with a total ingress outage.
- **Verify with new connections, never reused ones.** Envoy pools upstreams;
  a `200` may be a surviving connection. Confirm `upstream_cx_total`
  increments before calling anything green.

## Fingerprints (symptom → first rung)

| Symptom | First rung | Why |
|---|---|---|
| Every HTTPS route 503 at exactly 5.0s, `upstream_cx_connect_fail == upstream_cx_total` (+1 per request) | Rung 1 (`ss -tnpe`) | Deterministic Envoy upstream timeout = the proxy's socket never completes, not L3 |
| 503 immediate (<1s) | Rung 4 (policy drops) | Fast fail = no endpoints, rejected connect, or an explicit deny |
| `000`/timeout, no HTTP status at all | Rung 0 (VIP without SNI) | Listener may be dead; a 404 in ~ms proves listener + TLS alive and moves diagnosis upstream |
| `curl` from node host netns to VIP:443 fails, pod reaches it fine | Not this skill's ladder — see the TIL below | Host-netns vs Gateway L7 is a separate neighbourhood with its own history |

## Evidence Ladder (climb in order, cheapest first)

| # | Question | Measurement | Cost |
|---|---|---|---|
| 0 | Is the listener alive? | `curl -k` the VIP **without SNI** (`https://<VIP>/`) | seconds, no root |
| 1 | Who fails, toward where? | `ss -tnpe \| grep <pod-ip>` — process, pid, cgroup, **fwmark** in one line | seconds, no root |
| 2 | What does the mark imply? | `ip route get <dst> mark <M>` per mark seen | seconds, no root |
| 3 | Did it reach the TCP stack? | `/proc/net/snmp` + `/proc/net/netstat` delta, idle vs failing window | no root |
| 4 | What did the policy engine say? | `cilium-dbg monitor --type drop`, `--related-to <ep>` | via agent |
| 5 | Where did the skb die? | `tracepoint:skb:kfree_skb` (`location` + `reason`) | root, punctual |
| 6 | What does the proxy say? | `cilium-dbg envoy admin clusters/metrics` (`cx_connect_fail` vs `cx_total`) | via agent |
| 7 | What do the host rules say? | `ip rule show`, tables 2004/2005/2006 | read needs no root |

Rung 0 is the highest-value step in the whole ladder: in the incident the
reported symptom looked like a dead listener (`000000`); one SNI-less
request returned `404` in 2ms and moved the entire diagnosis to the
upstream — avoiding an hour of listener panic.

## Mark Map (read a fwmark in one glance)

`skb->mark` is 32 bits: identity in the high 16 bits, role magic in `0xf00`.

- `0x80b00` = identity `8` (`reserved:ingress`, "from the ingress proxy") +
  magic `0x0b00` (egress + "carries identity"). A socket whose identity says
  ingress but whose magic says egress-proxy is the proxy-return family.
- Magic per rule: `0x0200` proxy-ingress, `0x0a00` proxy-return,
  `0x0b00` egress-with-identity. Each magic wants an `ip rule` to its table;
  Cilium installs the egress-proxy one **only with IPsec/WireGuard**
  (`requireFromProxyRoutes`) — a component emitting a mark for which no
  route exists is an upstream bug, not a misconfiguration.
- `ip route get <dst> mark <M>` translates any mark to its routing fate in
  milliseconds (e.g. mark `0xa00` → `dev cilium_host table 2005` =
  re-forwarded, never delivered).

## Anti-Patterns (each earned in the incident)

- Concluding health from empty telemetry (see Hard Rules).
- Knob roulette on the live cluster: three merge → reconcile → verify cycles
  (BBR scope, hostLegacyRouting, tproxy), each ~10 min, none with a prior
  discriminator, all reverted the same day.
- Verifying with reused connections (see Hard Rules).
- Reasoning about *configuration* when the fault is in the *observation
  plane*: three green dashboards coexisted with a total outage.
- Assuming "pod healthy ⇒ path healthy" (see Hard Rules).

## Escalation (when this stops being debugging)

When the evidence shows the component emits a mark for which no route
exists (rung 2 contradicts rung 7 and no knob changes the mark), stop
tuning: file upstream with the bundle (versions, `cilium status`, CNP pair,
monitor excerpt, CT excerpt, marks, `ip route get` per mark, Envoy
counters, discarded knobs). Precedent: `cilium/cilium#49784` (ours),
`cilium/cilium#46422` (same mark, same signature).

## Neighbourhood (same area, different failure)

- `.agents/skills/design-cilium-policy/SKILL.md` — owns CNP authoring
  (ADR-081 Gates A/B/C, lanes, tiers). This skill never writes policy.
- `.agents/skills/k3d-local-dev/SKILL.md` — owns pre-merge validation.
  This skill never creates clusters or applies manifests.
- `docs/til/2026-10-17-cilium-gateway-l7-unreachable-from-node-host-netns.md`
  — host-netns vs Gateway L7 reachability: a DIFFERENT failure mode in the
  same neighbourhood. Do not conflate them.
