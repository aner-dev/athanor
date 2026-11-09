# `ip route get from <ip>` without `iif` lies

## Context

During datapath triage it is tempting to ask the FIB "how would a
packet FROM this source reach that destination" with
`ip route get <dst> from <src>`.

## Surprise

Without `iif <iface>`, the lookup ignores the ingress-interface
dimension of policy routing: RPDB rules keyed on `iif`, fwmark-derived
routing (TPROXY marks), and Cilium's per-interface programs all depend
on where the packet ARRIVED, not just its addresses. A bare `from`
answers a question the datapath never asks, and on a node with TPROXY +
Cilium that answer routinely points at a device/table the real packet
never touches.

## What to do next time

- Always `ip route get <dst> from <src> iif <ingress-if>` with the real
  ingress interface (usually the physical one, `eth0`, for north-south
  doubt). No `iif` = no verdict.
- If the answer still disagrees with `cilium-dbg monitor --type trace`,
  trust the trace: it is the datapath, the FIB dump is the model.

## Related

- `.agents/skills/gateway-upstream-triage/SKILL.md` — step 7.
