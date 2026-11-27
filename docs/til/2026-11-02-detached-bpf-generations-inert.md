# Detached BPF generations are inert until proven consulted

## Context

`bpftool net show` / `bpftool map show` on the node can show several
generations of Cilium programs/maps: old pins left behind by agent
restarts (the 2026-11-02 node had rebooted; Cilium restarted ~139m
before triage) sitting next to the live ones.

## Surprise

A listed program is not a running program. Detached or superseded
generations are inert bytes — they consume IDs and confuse `bpftool`
dumps, but the datapath never executes them. Concluding "the fix is
loaded" (or "the old policy still applies") from a `bpftool` listing
alone mistakes inventory for execution.

## What to do next time

- After any "is the new program live?" question, prove consultation:
  traffic through the path (`cilium-dbg monitor --type trace`) or a
  per-program counter moving — never the listing alone.
- When in doubt, the generations check in
  `.agents/skills/gateway-upstream-triage/SKILL.md` (step 8) is the
  procedure: list, identify the live generation by attachment
  (`bpftool net show` TCX links), then prove with traffic.

## Related

- `docs/til/2026-11-02-cilium-l7-proxy-outage.md` — agent/envoy restarts
  did not fix the stall; the running datapath, not the restart count,
  was the evidence that mattered.
