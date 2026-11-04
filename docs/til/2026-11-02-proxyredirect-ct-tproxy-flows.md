# The ProxyRedirect conntrack flag marks TPROXY flows — read TxFlagsSeen, not the flag alone

## Context

`cilium-dbg bpf ct list global` during the 2026-11-02 stall showed
entries flagged `ProxyRedirect` for host→Forgejo:3000 and
ingress→headscale:8080, while healthy L4 flows (host→Grafana:3000,
vmagent→Forgejo) showed `TxClosing`.

## Surprise

`ProxyRedirect` alone is not a fault signature — it is just how Cilium
marks flows steered to the L7 proxy via TPROXY. The verdict is in the
flags/counters next to it:

- Trabado: `ProxyRedirect` + `TxFlagsSeen=0x00` + `RxClosing` +
  `Packets=0` — Envoy accepted the redirect but never completed
  upstream; nothing ever came back.
- Sano: `TxClosing` (or any forward progress with packets both ways).

Grep for `ProxyRedirect` to FIND the L7 flows, then read `TxFlagsSeen`
to JUDGE them. Alerting on the flag alone pages on every healthy
proxied connection.

## What to do next time

- Watch one fresh sport across a single curl
  (`... | grep <sport>` in a short loop) instead of snapshotting the
  whole table: one flow, one verdict, no cross-traffic noise.
- The exact watch procedure lives in
  `.agents/skills/gateway-upstream-triage/SKILL.md` (step 3).

## Related

- `docs/til/2026-11-02-cilium-l7-proxy-outage.md` — root-cause section
  with the live values.
