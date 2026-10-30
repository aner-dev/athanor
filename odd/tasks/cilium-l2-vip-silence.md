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

- [x] T1 — Laptop vantage verdict CLOSED (`.98/24`, 2026-10-30): `arping -c 3`
  5/5 ANSWER, unicast replies from single MAC `D8:43:AE:6E:7E:95` (3–14ms);
  `nslookup ... .242` OK (→ `.241`); `ssh -p 2222` L4 OK (`Permission denied
  (publickey)`, expected); `ping .240` 100% loss with `Redirect Host` +
  `Destination Host Unreachable` sourced from unknown `.239`. Owner: human.
  Refines the problem: ARP replies EXIST on the wire (external vantage hears
  them) while the node-local prober hears nothing; plus an L3 anomaly
  (`.239` redirect) and a MAC to identify (node eth0? Cilium? third actor?).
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
- L4 — T1 partial (laptop `.98/24`, 2026-10-30): `nslookup ... .242` OK
  (→ `.241`); `ssh -p 2222` L4 OK (`Permission denied (publickey)`, expected);
  `ping .240` 100% loss with `Redirect Host (New nexthop: .240)` +
  `Destination Host Unreachable` sourced from unknown `.239`; `arping`
  produced NO data (zsh autocorrected to `_arping`, binary likely absent on
  Debian slim — retry pending). Read: not node-specific (laptop also fails
  L3 to `.240`) while `.242` serves L7 → per-VIP state divergence, input to T2.
- L6 — Correction to L5: `.239` IS the node itself (`eth0` =
  `192.168.100.239/24`, MAC `d8:43:ae:6e:7e:95` = the ARP reply source).
  The `.239 INCOMPLETE` entry was pod-netns vantage, not node-vantage.
  Standing hypothesis: host kernel answers VIP ARP (check `proxy_arp`),
  watchdog pod in separate netns is structurally deaf to host-MAC replies →
  SILENT is a measurement artifact. Laptop `ping .240` failure is consistent
  with LB VIPs having no ICMP backend (L4/L7 proven OK). T2 rebriefed:
  confirm mechanism (proxy_arp vs Cilium L2 responder), upstream-correct
  watchdog design (host-netns? TCP-health instead of ARP?).
- L7 — `proxy_arp` reads 0 on `eth0` and `all`: kernel is NOT the answerer.
  Answerer is almost certainly the Cilium agent L2 responder (replies carry
  the selected interface MAC — consistent with upstream behavior). Pod-netns
  deafness stands as the SILENT mechanism. Node `ip neigh` holds no VIP
  entries (pod-table `.239 INCOMPLETE` explained).
