# cilium-l2-vip-silence — ODD feature doc

Steady-state ARP silence on LB VIPs (.240–.244) from the node vantage.
Watchdog detection is proven (post-#201); the silence itself is unexplained.
Research-first slice: no fix is pre-decided.

## Specs

- S1 — Watchdog verdict (post-#201, node vantage), verbatim:
  `SILENT: 192.168.100.240 ... not answering ARP on eth0` (jobs
  `arp-watchdog-29888450/55/60` Failed). 5/5 VIPs SILENT with healthy agent.
- S2 — Cold-boot hypothesis REFUTED: reboot already done (up 31 min, boot
  ~17:31 vs #201 merge 17:28); leases re-announced (`cilium-l2announce-*`
  holder `athanor-node-01`), datapath OK (`curl -sk https://.240:443` → 404
  Envoy), yet ARP silence persists → steady-state, not lease race.
- S3 — `ip neigh` (node): VIPs without MAC (`.239 INCOMPLETE`, `.242 FAILED`,
  no `.241` entry). Phone via `.242` Blocky proves LAN datapath works →
  node-vantage suspect, laptop vantage decisive (outputs pending).
- S4 — Transport facts: SSH to `.241:2222` (forgejo) works from node (TCP OK);
  so the silence is ARP-specific, not L3-down.
- S5 — Non-goals: front-door `:443` 403 (upstream `cilium/cilium#49297`,
  tracked separately); phone path; docs lanes (all merged).

## Tasks

- [ ] T1 — Collect laptop vantage verdict (BLOCKED: `arping -c 3` ×5 VIPs,
  `nslookup forgejo.athanor.local .242`, `ssh -p 2222 git@.243`,
  `ping -c2 .240`). Owner: human. Unblocks T2 interpretation.
- [ ] T2 — Bounded research (delegated-direct, read-only): live BPF/LB-IPAM
  state (`cilium-dbg` LB map, L2 announcement lease objects, agent
  `enable-l2-announcements`/devices config, kube-proxy-replacement mode) +
  upstream Cilium L2 requirements for single-node. Returns: ranked causes +
  evidence per S1–S4, no fix. Route trigger: mapping (4+ areas).
- [ ] T3 — Decide fix from T2 ranking (parent, one focused question max if a
  product/design decision is truly open; else decide inline).
- [ ] T4+ — Implement per T3 (work units ≤ slice heuristic, verify by effect:
  node `arping` + laptop vantage; TDD n/a — datapath, mode source: session).

## Log

- L1 — User (2026-10-30): `dale, convertilo en proximo slice y planea el ODD y/o research para fixearlo`
- L2 — Slice created from merged-lanes session; T1 awaits laptop outputs
  requested earlier (`arping`/`nslookup`/`ssh -p 2222`/`ping` + laptop net
  check). TDD disabled (verify by effect), delivery `ask-on-risk`, route
  delegated-direct (mapping trigger foreseen at T2).
- L3 — Doc relocated to slice branch `fix/cilium-l2-vip-silence` as first
  commit; execution continues in a fresh session (resume via `mem_context` →
  `mem_search` → task file).
