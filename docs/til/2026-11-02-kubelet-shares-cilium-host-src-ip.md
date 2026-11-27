# kubelet shares the cilium_host source IP — CT diffs need an owner check

## Context

During the 2026-11-02 stall, the Forgejo pod showed a `SYN_RECV`
pile-up sourced ENTIRELY from `10.42.61.59` — Cilium's host IP. The
first reading was "Envoy cannot complete upstream", and it was right,
but it was under-evidenced: kubelet probes originate from that same
IP, so a pile-up from `10.42.61.59` is equally consistent with "kubelet
probing a dead pod".

## Surprise

`cilium_host`'s IP is a shared source identity: kubelet health checks
and Envoy upstream connections leave the node wearing the same address.
A conntrack diff (or a `SYN_RECV` count) keyed on that IP cannot
attribute the flow — every entry is polluted by the other sender until
an owner check (`ss -tnp` on both ends, probe timing vs kubelet
interval, `curl` with a fresh sport as correlator) splits them.

## What to do next time

- Never attribute a `cilium_host`-sourced flow by IP alone. Pair every
  CT observation with `ss -tnp` owner output or a fresh-sport probe
  whose timing only your probe can explain.
- Procedure: `.agents/skills/gateway-upstream-triage/SKILL.md`
  steps 3 (fresh sport) and 5 (owner check).

## Related

- `docs/til/2026-11-02-cilium-l7-proxy-outage.md` — the pile-up that
  taught this.
