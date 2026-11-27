# TIL 2026-11-04 — Identical xDS diff means the fault is below xDS

## Context

Gateway Envoy→pod stall: every `:443` route 503s at exactly 5.0s with healthy
EDS, while TCP `:9444` and direct ClusterIP stay green. Full story in
[gateway-envoy-postmortem](../research/gateway-envoy-postmortem.md).

## Surprise

Dumping both clusters from the same live Envoy and diffing them returned
**IDENTICAL** (no `transport_socket`/`upstream_bind_config`/`connect_timeout`
anywhere) — and that was the most valuable result of the week, not a failed
experiment. An identical config across a dead path and a live path eliminates
the entire config layer in one move and promotes the fault below xDS
(kernel/datapath reply path). Same for the reboot that changed nothing: a
negative result with teeth, because it permanently closed the state hypothesis
instead of narrowing a corridor.

## Next time

When the symptom is deterministic and the config looks right, run the
*elimination* experiments first: normalized config diff (dead vs live from the
same process), reboot-as-judge, minimal generic repro — before the twelfth
privileged batch. And when BPF host routing is on with hostNetwork TPROXY
Envoy, check `bpf.hostLegacyRouting: true` early (precedents
`cilium/cilium#35559` via `#30510`, `#32592`).
