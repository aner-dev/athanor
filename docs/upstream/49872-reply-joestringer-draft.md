# DRAFT — reply to joestringer on cilium/cilium#49872 (NOT POSTED)

> "At first glance this looks like it simply breaks L7 functionality. Exactly
> what have you tested?"

Thanks — fair read on first glance, here's the test list, then the three
questions back.

## What was tested (live single node: Cilium 1.20.4, k3s, kernel 7.1.9, Tailscale co-tenant)

1. **Mark-probe matrix** — plain TCP socket to pod:3000, same route/source,
   one mark at a time: `0x0`/`0x80b00`/`0xa00`/`0x80000`/`0x35550f01`/
   `0x35080f01` all establish; only `0x200` fails, and at `connect`
   (ENETUNREACH via table 2004), not on the reply. The mark alone never
   breaks delivery.
2. **Transparent-vs-plain A/B** — same socket, route, source, `SO_MARK`,
   fixed sport, `IP_TRANSPARENT` as the only variable, traced through four
   `-j LOG` checkpoints: plain establishes (PRE `0x35550f01` → PRE2
   `0x35080f01` → POST/FLT/END); transparent times out (PRE `0x35550f01` →
   PRE2 `0x80200`, nothing after) while alive, then one complete pass after
   the socket dies. Reproduced without Envoy in 12 lines.
3. **Restore arithmetic** — conntrack `mark=0x80000` on the flow + healthy
   ASSURED flows confirm the `CONNMARK --restore-mark --nfmask 0xff0000`
   re-OR (`0x200 | 0x080000 = 0x80200`).
4. **Martian 1:1** — `in_martian_src` delta matches lost SYN-ACKs exactly
   (+5/5, +4/0 in the sysctl A/B below); snmp stays flat on this path.
5. **Sysctl A/B** — guard removed so the clobber happens in both rows:
   `all=1` → timeout +4; `all=0` → establishes +0; PRE2 `0x80200` in both.
   Later: `all=0 + ingress-veth=1` → timeout +4 (OR semantics measured).
6. **Post-guard service** — every Gateway host 503/5.004s → 200/302 in
   4–13ms; L7-CNP backends (flux, longhorn, registry) still enforced;
   martians back to 0 per attempt.

## What was NOT tested

The 17 iptables goldens containing the rule are `addProxyRules` **input**
fixtures, not generator expectations — I read the test rather than assuming.
Tell me which you prefer (fake-netfilter A/B or a generator-assertion update)
and I'll add it.

## The three questions (PR body Q1–Q3, briefly)

- **Q1 (intent):** the rule comment says "any->pod redirect proxied traffic to
  host proxy" — a reply to a *local* transparent socket is not that traffic,
  so skipping identity-marked (`0x0f00`) packets preserves the rule's intent.
- **Q2 (validity):** `0x200` + restored identity bits has no consumer anywhere
  in rules or tables — invalid-by-construction, regardless of which lookup
  rejects it.
- **Q3 (layer):** if the reply must carry to-proxy, I'll rework to table 2004
  (unicast for pod sources, preserving ingress-TPROXY `local`) — say the layer
  and I'll rewrite.

## Template/AI-policy status (completing with this reply)

- [x] Read Submitting a pull request; follow the Generative AI Policy.
- [x] Commits signed off (DCO); Fixes: #49784 to be added to the commit message.
- [x] Release note: `iptables: skip the to-proxy mark for identity-marked packets…`.
- [x] Tested live as above (kind N/A — needs a real node with the agent chain).
- [ ] AI disclosure: **AIL:1 — drafting assistance only; every measurement,
  A/B and the diff itself checked by hand on the affected node.**
