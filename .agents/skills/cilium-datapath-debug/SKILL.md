---
name: cilium-datapath-debug
description: >
  Trigger: gateway 503, upstream connect timeout, cx_connect_fail, datapath,
  cx_none_healthy, none_healthy, envoy admin metrics, fingerprint, ip rule,
  fwmark, skb, reply lost, kfree_skb, martian source,
  in_martian_src, IP_TRANSPARENT, src_valid_mark, toFQDNs egress deny,
  fqdn cache empty, DNS proxy received zero, instant unreachable /
  EHOSTUNREACH with DNS resolving. Read-only
  live-node diagnosis of Cilium datapath failures: symptom fingerprints, the
  evidence ladder, and the anti-patterns earned in the 2026-11-04
  proxy-return incident, the 2026-11-06 transparent-socket mark clobber,
  and the 2026-11-12 ToFQDNs deny-vs-no-route incident.
  Diagnosis only.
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
- **The authoritative artifact for "what is this endpoint allowed to do" is the
  endpoint policy map**: `cilium-dbg bpf policy get <endpoint-id>` lists the
  allowed peers and ports. A probe that times out with no `policy-verdict` line
  and no drop event is **not** proof of a policy deny (re-measure; see the
  probe-reliability rules in `docs/conventions/netshoot-probe-standard.md`), and
  a probe that succeeds is **not** proof the intent is right — an address lane
  can allow something the policy meant to name by identity.

## Fingerprints (symptom → first rung)

| Symptom | First rung | Why |
|---|---|---|
| Every HTTPS route 503 at exactly 5.0s, `upstream_cx_connect_fail == upstream_cx_total` (+1 per request) | Rung 1 (`ss -tnpe`) | Deterministic Envoy upstream timeout = the proxy's socket never completes, not L3 |
| 503 immediate (<1s) | Rung 6 **before** rung 4 | Fast fail has two families: an explicit policy deny, OR `upstream_cx_none_healthy` climbing (EDS had no healthy host, so Envoy never attempted a connection). The counter tells them apart in one command; rung 4 alone will find nothing in the second case |
| `000`/timeout, no HTTP status at all | Rung 0 (VIP without SNI) | Listener may be dead; a 404 in ~ms proves listener + TLS alive and moves diagnosis upstream |
| `curl` from node host netns to VIP:443 fails, pod reaches it fine | Not this skill's ladder — see the TIL below | Host-netns vs Gateway L7 is a separate neighbourhood with its own history |
| Reply logged at mangle PREROUTING but never at mangle INPUT, mark differs between the two hooks (`0x35550f01` → `0x80200`), `cilium-dbg monitor` shows zero drops, no TCP error counter moves | Rung 2b, then 5b | Silent martian: `fib_validate_source` resolves the **source** with the skb mark; a `LOCAL`-type result is `-EINVAL` and the skb dies between the hooks, counted only in `rt_cache` |
| Instant unreachable (`EHOSTUNREACH` / `no route to host`, single-digit ms) on `toFQDNs` egress while DNS resolves | Rung 4b **before** rung 4 | With `policyDenyResponse: icmp` a policy deny answers ICMP, not timeout, and hubble `--verdict DROPPED` stays empty. The proxy-received counter tells deny apart from route in one command; rung 4 alone proves nothing in the deny case |

## `cilium-dbg envoy admin` — what the surface actually is (measured 2026-11-11)

Rung 6 runs through this command, so know its real shape before betting a
diagnosis on it:

```
cilium-dbg envoy admin <subcommand>
  certs  clusters  config  listeners  logging  metrics  serverinfo
```

- **There is no `stats` subcommand.** `cilium-dbg envoy admin stats` prints
  usage; the counters live under `metrics`. A triage that "read stats" and got
  usage output has measured nothing.
- `metrics` reports the counters per cluster under the short admin names
  (`upstream_cx_none_healthy`, `upstream_cx_connect_fail`, `rq_timeout`);
  the same counters scraped into Prometheus carry the sanitized
  `envoy_cluster_upstream_*` spelling (see
  `docs/til/2026-11-02-envoy-metrics-colon-vs-underscore.md`). Grep each
  surface with its own spelling or you will report a counter as absent.
- Read the three upstream counters together, never one alone: `none_healthy`
  (no host to connect to), `connect_fail` (connect attempted, not completed),
  `rq_timeout` (connected, reply late). `rq_timeout = 0` while `none_healthy`
  climbs excludes the 5.0 s deterministic timeout family by construction.

## Evidence Ladder (climb in order, cheapest first)

| # | Question | Measurement | Cost |
|---|---|---|---|
| 0 | Is the listener alive? | `curl -k` the VIP **without SNI** (`https://<VIP>/`) | seconds, no root |
| 1 | Who fails, toward where? | `ss -tnpe \| grep <pod-ip>` — process, pid, cgroup, **fwmark** in one line | seconds, no root |
| 2 | What does the mark imply? | `ip route get <dst> mark <M>` per mark seen | seconds, no root |
| 2b | Does the **source** validate under that mark? | `/proc/net/stat/rt_cache`, column `in_martian_src`: delta across one controlled connection vs an idle window | seconds, no root |
| 3 | Did it reach the TCP stack? | `/proc/net/snmp` + `/proc/net/netstat` delta, idle vs failing window | no root |
| 4 | What did the policy engine say? | `cilium-dbg monitor --type drop`, `--related-to <ep>` | via agent |
| 4b | Did the DNS proxy see the query? | `cilium metrics list \| grep -E 'policy_l7.*fqdn'` (`received`/`forwarded`) + `cilium fqdn cache list` + packet counters of the `fqdn:*` rules in `cilium bpf policy get <ep>` | via agent |
| 5 | Where did the skb die? | `tracepoint:skb:kfree_skb` (`location` + `reason`) | root, punctual |
| 5b | Between which two hooks? | `-j LOG` **inserted** at mangle PREROUTING pos 1, **appended** to the same chain (after the suspect rule), plus mangle INPUT, filter INPUT pos 1 and appended | root, punctual |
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
- Clobber family: `CILIUM_PRE_mangle` carries
  `-m socket --transparent ... -j MARK --set-xmark 0x200/0xffffffff`
  ("any->pod redirect proxied traffic to host proxy"). It matches any
  transport socket that is `IP_TRANSPARENT` — including a **connecting**
  upstream socket — and overwrites the mark. The `CONNMARK --restore-mark`
  that follows then re-ORs the connmark's `0xff0000` bits, so
  `0x35550f01` becomes `0x80200`, whose `0x200` routes to table 2004
  (`local default dev lo`) and fails source validation.
  Guard that fixes it (narrow, reversible):
  `iptables -t mangle -I CILIUM_PRE_mangle 1 -m mark --mark 0x0f00/0x0f00 -j RETURN`
  — a packet already carrying a Cilium identity magic must not be rewritten.
  Cilium excludes `0xe00/0xf00` and `0x800/0xf00` there but not `0x0f00`.

## Anti-Patterns (each earned in the incident)

- Concluding health from empty telemetry (see Hard Rules).
- Knob roulette on the live cluster: three merge → reconcile → verify cycles
  (BBR scope, hostLegacyRouting, tproxy), each ~10 min, none with a prior
  discriminator, all reverted the same day.
- Verifying with reused connections (see Hard Rules).
- Reasoning about *configuration* when the fault is in the *observation
  plane*: three green dashboards coexisted with a total outage.
- Assuming "pod healthy ⇒ path healthy" (see Hard Rules).
- **Trusting `ip route get` for an INPUT packet.** Without `from <src>` it
  answers the locally-generated case; with `from` it returns
  `Network is unreachable` for marks whose packets are in fact delivered.
  Three wrong conclusions in one incident came from this command alone. For
  input fate use rung 2b (`in_martian_src`) and rung 5b (per-hook LOGs).
- **Logging before the suspect rule.** A `-I` LOG at position 1 only shows
  the mark *entering* the chain, so a clobber in the chain is invisible by
  construction. Always add an **appended** checkpoint in the same chain.
- **Reading only `/proc/net/snmp` for drops.** Source-validation martians are
  not counted there; they land in `/proc/net/stat/rt_cache` as
  `in_martian_src`. "All snmp counters flat" is not "no drop".
- **Assuming the marked socket is the difference.** The right A/B is a socket
  you control with the same mark and the same missing attribute
  (`IP_TRANSPARENT` = 19) on a fixed source port; that reproduces a proxy bug
  without the proxy.
- **Reading `hubble observe --verdict DROPPED` as proof of "not policy".**
  With `policyDenyResponse: icmp` (this cluster's cilium helm values) a deny
  is answered with ICMP: instant `EHOSTUNREACH` in the pod, zero DROPPED
  flows. Ground truth is the verdict line in `cilium monitor`
  (`action deny, match none`), never the absence of DROPPED.
- **Assuming "DNS resolves, so FQDN policy works".** Resolution is L3-L4
  (DNS allowed to kube-dns); learning requires the DNS-proxy redirect.
  `fqdn cache list` empty plus `policy_l7{proxy_type="fqdn",received} 0`
  with FQDN policies loaded means the redirect is missing — and no agent
  restart repopulates the cache.

## Escalation (when this stops being debugging)

When the evidence shows the component emits a mark for which no route
exists (rung 2 contradicts rung 7 and no knob changes the mark), stop
tuning: file upstream with the bundle (versions, `cilium status`, CNP pair,
monitor excerpt, CT excerpt, marks, `ip route get` per mark, Envoy
counters, discarded knobs). Precedent: `cilium/cilium#49784` (ours),
`cilium/cilium#46422` (same mark, same signature).

When the evidence shows `received=0` on the FQDN proxy with policies loaded
(empty `fqdn cache list`, zeroed `fqdn:*` policymap counters, live DNS
bypassing at L3-L4), the defect is the missing proxy redirect, not transient
agent state: a restart is proven not to fix it, so do not retry one. File
upstream with the bundle (versions, `cilium status`, the fqdn metric lines,
cache list, monitor deny excerpt, policymap counters, discarded causes such
as node-local-dns or a host `:53` listener). Precedent:
`docs/til/2026-11-12-policy-deny-icmp-vs-no-route.md` (ours).

## Neighbourhood (same area, different failure)

- `.agents/skills/design-cilium-policy/SKILL.md` — owns CNP authoring
  (ADR-081 Gates A/B/C, lanes, tiers). This skill never writes policy.
- `.agents/skills/k3d-local-dev/SKILL.md` — owns pre-merge validation.
  This skill never creates clusters or applies manifests.
- `docs/til/2026-10-17-cilium-gateway-l7-unreachable-from-node-host-netns.md`
  — host-netns vs Gateway L7 reachability: a DIFFERENT failure mode in the
  same neighbourhood. Do not conflate them.
