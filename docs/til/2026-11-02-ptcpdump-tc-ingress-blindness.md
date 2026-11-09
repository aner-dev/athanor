# ptcpdump on TC is blind to pod→host traffic

## Context

During the 2026-11-02 gateway-Envoy stall triage, `ptcpdump` (attached
at the TC layer) was one of the first capture tools reached for to watch
the Envoy→pod upstream path on the node.

## Surprise

A TC hook only sees packets that traverse that TC ingress/egress path.
Traffic originating from a pod toward the host (pod→host, e.g. return
path of a TPROXY-redirected flow, or host-consumed ClusterIP traffic
that never leaves via the physical TC ingress) never crosses the TC
hook `ptcpdump` is watching — so the capture shows nothing even while
the flow is alive. Absence in a ptcpdump capture is not absence on the
wire; it is absence at that hook point.

## What to do next time

- Before concluding "no traffic", name the hook point and the expected
  path: does this flow cross TC ingress of `eth0`/`cilium_host` at all?
- For pod→host doubt, capture at both ends (pod netns via
  `kubectl debug`, host via TC) or use `cilium-dbg monitor --type trace`
  which follows the Cilium datapath, not one TC hook.
- Record the interface + hook + direction in the triage notes, so a
  later reader does not re-derive why the capture was empty.

## Related

- `docs/til/2026-11-02-cilium-l7-proxy-outage.md` — the stall where this
  blindness cost a triage round.
- `.agents/skills/gateway-upstream-triage/SKILL.md` — step 4 (filtered
  `cilium-dbg monitor` instead of a blind TC capture).
