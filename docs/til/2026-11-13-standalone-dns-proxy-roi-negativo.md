---
tags: [networking, dns, cilium]
---

# Standalone DNS proxy is ROI-negative for the fqdn-egress incident

## Context

While debugging the dead ToFQDNs hop (redirect installs with `rules.dns`, proxy stays mute: EAI_AGAIN, empty FQDN cache), the upstream doc for the Standalone DNS Proxy (alpha) came up as a possible escape hatch: a separate DaemonSet that shares DNS load with the in-agent proxy and talks to the agent over gRPC for policy + query results.

## Surprise

It is the architectural cousin of the same broken hop, not a bypass. Three structural reasons it cannot fix this incident: (1) it rides the **same redirect path** (TPROXY/BPF) and consumes the **same agent-supplied policy** over gRPC — the hop that is mute (proxy dial upstream, cache write) is identical on both sides; (2) it is **alpha with known gaps** — no DNS metrics (only the in-agent proxy emits them), no new-identity allocation while the agent is down, gRPC as a new failure domain; (3) enabling it costs a Helm change (`l7Proxy` + `dnsProxy.proxyPort` + `standaloneDnsProxy.enabled`) plus an agent rollout restart for **zero evidence** against the observed EAI_AGAIN signature. L5-Q2 in `odd/tasks/fqdn-egress-recovery.md` already ruled it out on the redirect-sharing ground before the doc was read; the doc confirms the ruling.

## Next time

When the proxy is mute with the redirect provably installed, test the redirect's preconditions first (B0 `accept_local` on `lxc*`, module presence, `src_valid_mark`) and read the agent's dial path — not a second proxy behind the same redirect. Revisit standalone only after the in-agent path proves healthy and scale (not correctness) demands isolation, with its own canary and a rollback plan for the agent restart.

## Operator's words

"parece ROI negativo" — recorded as the verdict: out of the DNS-only L7 standard (in-agent `rules.dns` + `toFQDNs`, proven by canary), explicitly not merged into this incident's fix path.
