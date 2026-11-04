# NOTRACK means zero kernel SYN_SENT is normal — do not chase it

## Context

Flows that Cilium/CNP exempts from conntrack (NOTRACK, e.g. via
`iptables -t raw` or Cilium's own bypass for selected paths) show no
kernel-side connection-state progression: no `SYN_SENT`, no counters
where the triager expects them.

## Surprise

The missing `SYN_SENT` looks exactly like "the SYN never left" — the
classic blackhole signature — but for a NOTRACKed flow there is no
tracker that could HAVE recorded it. Chasing the absent state with
retransmit theories burns a triage round on a mechanism that is working
as configured.

## What to do next time

- Before reading conntrack absence as packet absence, check whether
  the path is NOTRACKed (`iptables-save -c` raw table, Cilium
  no-track CIDRs). Absence of state on a NOTRACKed path is the
  expected reading, not a symptom.
- Prove packet fate with `cilium-dbg monitor --type trace/drop`
  instead: the datapath trace sees packets conntrack never will.

## Related

- `.agents/skills/gateway-upstream-triage/SKILL.md` — steps 4 and 6
  (monitor trace first, iptables counters to place the path).
