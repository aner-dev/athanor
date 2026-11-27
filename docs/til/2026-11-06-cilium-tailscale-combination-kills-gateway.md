# Two correct components killed the Gateway — check the combination, not the culprit

2026-11-06. Full mechanism:
`docs/til/2026-11-06-transparent-socket-mark-clobber.md`. Full arc:
`docs/research/postmortem-2026-11-06-gateway-mark-clobber.md`.

## The one-line version

Cilium + Tailscale on one node = Gateway L7 down — with neither component
misconfigured. Cilium rewrites the skb mark of transparent-socket replies;
Tailscale sets `net.ipv4.conf.all.src_valid_mark=1`; the kernel then validates
the reply's *source* against the rewritten mark, lands in a table with no
unicast route, and drops it as a silent martian. Every Gateway host answered
`503` at exactly 5.0s with zero telemetry anywhere.

## Why this is the unit of analysis

The incident burned a day on "find THE culprit": three datapath knobs (BBR,
hostLegacyRouting, tproxy) changed nothing, the mark was exonerated twice by a
lying command, and rp_filter died clean. The bug was never *in* a component —
it was in the *interface*: a globally-rewritten mark times a globally-consulted
sysctl. The A/B that closed it varied exactly one property (`IP_TRANSPARENT`,
12 lines, no proxy) and reproduced the whole outage.

## Checklist for the next one

1. If the drop depends on a sysctl, find **who writes it** (binary, boot
   order) — an empty `sysctl.d` grep is not "nobody".
2. If the mark changes between hooks, suspect the **source** lookup; `ip route
   get` without `from` lies.
3. A zero counter is not "no drop" — ask which counter *could* count it
   (`in_martian_src` in `/proc/net/stat/rt_cache` here).
4. "Dies alive, lives dead" points at `-m socket` matches.
5. `all=1` by a co-tenant is node-global — document the combination.
